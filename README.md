# CE Work OpenCode Beta — v2 (fixed build)

> Changes vs the original package:
> - **Correct model IDs**: `zai-coding-plan/glm-5.2` (Z.AI Coding Plan) and `kimi-for-coding/k2p7` — the original `zai/glm-5.2` / `kimi/kimicode-4.7` do not resolve in OpenCode.
> - **Monitoring parity with the Codex path** in `references/opencode-delegation-workflow.md`: explicit background launch (`run_in_background: true`) + foreground poll loop, a deterministic `result-batch-N.json` completion signal, and `--format json` output.
> - **Dual-runner config template** (`templates/config.local.yaml`) keeping Codex (`/ce-work-beta`) and OpenCode (`/ce-work-opencode-beta`) side by side.
> - **`extras/ce-seed-codex-config.sh`**: optional global SessionStart hook that auto-seeds the dual-runner config into every repo. See `SETUP-GLOBAL.md`.

---

# CE Work OpenCode Beta Setup

This package installs a **separate Compound Engineering command**:

```text
/ce-work-opencode-beta
```

It keeps the existing Codex command separate:

```text
/ce-work-beta
```

## Intended workflow

1. Claude Code handles `/ce-brainstorm`.
2. Claude Code handles `/ce-plan`.
3. Use `/ce-work-opencode-beta` to delegate implementation to OpenCode models.
4. Claude Code handles orchestration, git, final validation, and shipping.
5. Optional review can be done by Codex or Claude.

## Commands

### Existing Codex implementation path

```text
/ce-work-beta path/to/plan.md delegate:codex
```

### New OpenCode implementation path

```text
/ce-work-opencode-beta path/to/plan.md
/ce-work-opencode-beta path/to/plan.md model:zai-coding-plan/glm-5.2 reviewer:codex
/ce-work-opencode-beta path/to/plan.md model:kimi-for-coding/k2p7 reviewer:codex
```

## Files in this zip

```text
ce-work-opencode-beta/
  SKILL.md
  references/
    opencode-delegation-workflow.md
    codex-delegation-workflow.md
    shipping-workflow.md
    non-code-execution.md
    review-findings-followup.md
    tracker-defer.md
  templates/
    config.local.opencode-example.yaml
install.sh
README.md
```

## Install OpenCode

### npm

```bash
npm install -g opencode-ai@latest
opencode --version
```

### Homebrew

```bash
brew install anomalyco/tap/opencode
opencode --version
```

## Configure OpenCode auth/providers

```bash
opencode auth login
opencode auth list
```

Configure providers/models so OpenCode recognizes the model names you want.

Recommended models:

```yaml
work_delegate_opencode_model: zai-coding-plan/glm-5.2
# or
work_delegate_opencode_model: kimi-for-coding/k2p7
```

If OpenCode expects different provider/model names on your machine, use those exact names.

## Install the skill

From this unzipped package directory:

```bash
bash install.sh
```

Default target:

```text
~/.claude/skills/ce-work-opencode-beta
```

Override target if needed:

```bash
CLAUDE_SKILLS_DIR=/path/to/skills bash install.sh
```

## Project config

Inside each Compound Engineering project repo, create/update:

```text
.compound-engineering/config.local.yaml
```

### OpenCode + GLM + Codex review

```yaml
work_delegate: opencode
work_delegate_consent: true
work_delegate_decision: auto

work_delegate_opencode_model: zai-coding-plan/glm-5.2
work_delegate_opencode_agent: build
work_delegate_opencode_variant: high

work_delegate_reviewer: codex
```

### OpenCode + Kimi + Codex review

```yaml
work_delegate: opencode
work_delegate_consent: true
work_delegate_decision: auto

work_delegate_opencode_model: kimi-for-coding/k2p7
work_delegate_opencode_agent: build
work_delegate_opencode_variant: high

work_delegate_reviewer: codex
```

## Setup prompt to give Claude Code on your laptop

Paste this into Claude Code after unzipping:

```text
Please configure my Compound Engineering OpenCode delegation setup.

Goal:
- Keep `/ce-work-beta` for existing Codex implementation.
- Install/use `/ce-work-opencode-beta` as a separate command for OpenCode implementation.
- Claude should still handle `/ce-brainstorm` and `/ce-plan`.
- OpenCode should handle implementation with GLM or Kimi.
- Codex or Claude should review afterward.

Steps:
1. Verify `opencode --version` works. If missing, tell me to install `opencode-ai`.
2. Verify `opencode auth list` shows at least one provider.
3. Copy `ce-work-opencode-beta/` into `~/.claude/skills/ce-work-opencode-beta` unless already installed.
4. In this repo, ensure `.compound-engineering/config.local.yaml` exists.
5. Configure OpenCode delegation:
   work_delegate: opencode
   work_delegate_consent: true
   work_delegate_decision: auto
   work_delegate_opencode_model: zai-coding-plan/glm-5.2
   work_delegate_opencode_agent: build
   work_delegate_opencode_variant: high
   work_delegate_reviewer: codex
6. Do not remove or modify the existing Codex `/ce-work-beta` path.
7. Do a dry config check only. Do not modify project source code unless I explicitly ask.
```

## Safety notes

- OpenCode workflow uses `opencode run --dangerously-skip-permissions` so it can edit/test in trusted repos.
- Use only in repos you trust.
- Claude remains responsible for reviewing diffs, commits, and shipping.
