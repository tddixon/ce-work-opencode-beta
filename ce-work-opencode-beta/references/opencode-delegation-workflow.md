# OpenCode Delegation Workflow

When `delegation_active` is true and `delegate_runner` is `opencode`, code implementation is delegated to the OpenCode CLI (`opencode run`) instead of being implemented directly. The orchestrating Claude Code agent retains control of planning, review, git operations, and final verification.

## Delegation Decision

If `work_delegate_decision` is `ask`, present the recommendation and wait for the user's choice before proceeding.

If `work_delegate_decision` is `auto` (default), state one line and proceed:

> "OpenCode delegation active. Delegating [N] units in [X] batch(es) using [model or OpenCode default]."

If all units are trivial, set `delegation_active` to false and proceed locally:

> "OpenCode delegation active. All units are trivial -- executing with Claude Code."

## Pre-Delegation Checks

Run once before the first batch. If any check fails, fall back to standard mode for the remainder of the plan execution.

### 0. Platform Gate

OpenCode delegation is only supported when the orchestrating agent is running in Claude Code. If the current session is Codex, Gemini CLI, OpenCode, or any other platform, set `delegation_active` to false and proceed in standard mode.

### 1. Environment Guard

Avoid recursive delegation:

```bash
if [ -n "$OPENCODE_SESSION_ID" ] || [ -n "$OPENCODE" ]; then
  echo "inside_opencode=true"
else
  echo "inside_opencode=false"
fi
```

If inside OpenCode, emit "Already inside OpenCode -- using standard mode." when delegation was explicitly requested; otherwise fall back silently.

### 2. Availability Check

Verify the OpenCode CLI is available:

```bash
command -v opencode
opencode --version
```

If missing, emit "OpenCode CLI not found (install via `npm i -g opencode-ai@latest` or `brew install anomalyco/tap/opencode`) -- using standard mode." and set `delegation_active` to false.

### 3. Auth/Provider Check

Run:

```bash
opencode auth list
```

If no provider is configured, emit "OpenCode has no authenticated provider -- run `opencode auth login` -- using standard mode." and set `delegation_active` to false.

### 4. Consent Flow

If `work_delegate_consent` is not true, ask once before delegation. Explain:

- Delegation sends implementation units to `opencode run` as a structured prompt.
- OpenCode may use the configured model/provider (`work_delegate_model`) or its default.
- OpenCode will be asked not to commit/push and to keep changes scoped to the repo.

On acceptance, write to `<repo-root>/.compound-engineering/config.local.yaml`:

```yaml
work_delegate_consent: true
work_delegate: opencode
```

Optionally also persist:

```yaml
work_delegate_opencode_model: <model>
work_delegate_opencode_agent: build
work_delegate_opencode_variant: high
work_delegate_reviewer: codex # or claude
```

On decline, disable delegation for this invocation or write `work_delegate: false` if the user wants it disabled for the project.

## Model Routing

Prefer runner-specific config keys from `<repo-root>/.compound-engineering/config.local.yaml`:

```yaml
work_delegate: opencode
work_delegate_opencode_model: zai/glm-5.2        # or kimi/kimicode-4.7
work_delegate_opencode_agent: build             # optional; implementation default
work_delegate_opencode_variant: high            # optional; passed as --variant when set
work_delegate_opencode_config: .opencode.json   # optional; only if supported by local OpenCode setup
work_delegate_reviewer: codex                   # optional; claude or codex
```

Resolution order for model:

1. `work_delegate_opencode_model`
2. backward-compatible `work_delegate_model`
3. OpenCode's own default config

When a model is set, pass it directly to OpenCode as `--model <value>`. If unset, omit `--model`.

## Batching

Use the same batching rules as Codex delegation: delegate all units in one batch unless the plan exceeds 5 units, then split at phase boundaries or into groups of roughly 5 without splitting units that share files.

## Prompt Template

Create a scratch directory:

```bash
SCRATCH_DIR="$(mktemp -d -t ce-work-opencode-XXXXXX)"
echo "$SCRATCH_DIR"
```

Write each batch prompt to `<scratch-dir>/prompt-batch-<batch-num>.md` using the same XML sections as Codex delegation:

- `<task>`
- `<files>`
- `<patterns>`
- `<approach>`
- `<constraints>`
- `<testing>`
- `<verify>`
- `<output_contract>`

Add these OpenCode-specific constraints:

```xml
<constraints>
- Do NOT run git commit, git push, or create PRs -- the orchestrating Claude Code agent handles git operations
- Restrict all modifications to files within the repository root
- Keep changes tightly scoped to the stated task -- avoid unrelated refactors, renames, or cleanup
- Resolve the task fully before stopping -- do not stop at the first plausible answer
- Report a concise JSON object at the end with status, files_modified, issues, summary, and verification_summary
- Write that exact JSON object to the absolute result-file path given in `<output_contract>` below, as the final step (this is the orchestrator's deterministic completion signal)
</constraints>
```

OpenCode does not currently enforce a separate `--output-schema` contract in the same way as `codex exec`, so the orchestrator creates its own deterministic signal and independently inspects the git diff.

**Result file contract.** Before launching, choose `RESULT_FILE="<scratch-dir>/result-batch-<batch-num>.json"` and embed its absolute path inside the prompt's `<output_contract>` section, instructing OpenCode to write its final JSON result there as the last action. The orchestrator polls for this file (see Execution Loop → Step B) and, independently, inspects the git diff. If the file never appears, fall back to parsing OpenCode's final stdout/log plus the diff.

## Execution Loop

### Clean-baseline preflight

Before first batch:

```bash
git diff --quiet HEAD
```

If tracked files are dirty, stop and offer: commit, stash, or continue in standard mode. Do not auto-stash user changes.

### Launch

Run delegation as **two separate tool calls** per batch — mirroring the Codex path — so long batches never hit the foreground timeout ceiling and Claude can poll progress.

**Step A — Launch (background, separate Bash call):** make a single Bash tool call with `run_in_background: true` set as the **tool parameter** (not a shell `&` suffix). The tool parameter is what removes the 2-minute timeout ceiling; a shell `&` inside a foreground call still hits it. Redirect output to a log file in the scratch dir so Step B can tail it. The call returns immediately with a background shell id.

```bash
opencode run \
  --dangerously-skip-permissions \
  --format json \
  ${OPENCODE_MODEL:+--model "$OPENCODE_MODEL"} \
  ${OPENCODE_AGENT:+--agent "$OPENCODE_AGENT"} \
  ${OPENCODE_VARIANT:+--variant "$OPENCODE_VARIANT"} \
  "$(cat <scratch-dir>/prompt-batch-<batch-num>.md)" \
  > "<scratch-dir>/run-batch-<batch-num>.log" 2>&1
```

`--format json` emits a structured event stream instead of formatted TUI output, which is more reliable to parse than scraping stdout.

**Step B — Poll (foreground, separate Bash calls):** after the launch call returns, make **new, separate** foreground Bash / `BashOutput` calls that poll until completion. Keeping the agent's turn active this way prevents the user from disturbing the working tree mid-run. Poll for either signal:
- the background shell exiting (process done), or
- `RESULT_FILE` (`<scratch-dir>/result-batch-<batch-num>.json`) appearing — the deterministic completion signal from the Result file contract above.

Between polls, read the tail of `run-batch-<batch-num>.log` to surface progress. Use a bounded sleep between polls; never block in a single long-running foreground call.

Where:
- `OPENCODE_MODEL` resolves from `work_delegate_opencode_model`, then `work_delegate_model`, then unset.
- `OPENCODE_AGENT` resolves from `work_delegate_opencode_agent`, defaulting to `build` for implementation when supported.
- `OPENCODE_VARIANT` resolves from `work_delegate_opencode_variant`, then unset.
- `work_delegate_opencode_config` is reserved for project-specific OpenCode setup. Only pass it if the local `opencode run --help` confirms the installed OpenCode supports a config/profile flag; otherwise rely on OpenCode's normal config discovery.

If a variable is unset, omit that flag. Do not pass empty strings or placeholder values.

### Result classification

After OpenCode exits (background shell done) or `RESULT_FILE` appears:

1. Inspect exit code.
2. Inspect git diff against HEAD.
3. Read OpenCode's final summary — from `RESULT_FILE` (`<scratch-dir>/result-batch-<batch-num>.json`) if present, else parse `run-batch-<batch-num>.log` / final stdout.
4. Classify:

| Signal | Classification | Action |
|---|---|---|
| Exit code non-zero and no useful diff | CLI failure | Rollback batch paths and fall back to standard mode |
| Exit code zero but no diff and task required changes | Task failure | Increment failure count; retry or fall back |
| Diff exists but verification failed/missing | Partial success | Keep diff only if useful; Claude fixes/verifies |
| Diff exists and verification passed | Success | Claude reviews, commits, and continues |

### User handoff block

Keep it brief:

> **OpenCode batch <batch-num> — <classification>**
> <short summary>
> **Files:** <changed files>
> **Verification:** <command/outcome or "Claude will verify next">
> **Issues:** <short list or "None">

### Commit on success

Claude Code handles commits:

```bash
git add <changed files>
git commit -m "feat(<scope>): <batch summary>"
```

## Review Handoff

After implementation, review is controlled by `work_delegate_reviewer`:

- `codex` -- run Codex review over the diff using `codex exec` or the existing CE review workflow.
- `claude` -- Claude Code reviews the diff itself.
- unset -- default to Claude Code review.

Recommended default for Trevor's workflow:

```yaml
work_delegate: opencode
work_delegate_model: zai/glm-5.2
work_delegate_reviewer: codex
```

Use Kimi for UI/product-heavy implementation and GLM for broad mechanical/codebase edits if both are available in OpenCode.

## Circuit Breaker

After 3 consecutive OpenCode failures, set `delegation_active` to false and emit:

> "OpenCode delegation disabled after 3 consecutive failures -- completing remaining units in standard mode."
