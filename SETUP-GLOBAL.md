# Global setup on a new machine

This installs `/ce-work-opencode-beta` alongside the existing `/ce-work-beta`
(Codex) command, and optionally auto-seeds the dual-runner config into every repo.

## 1. Prerequisites

```bash
# OpenCode (implementation runner)
npm install -g opencode-ai@latest      # or: brew install anomalyco/tap/opencode
opencode --version
opencode auth login                    # add Z.AI Coding Plan / Kimi For Coding / etc.
opencode auth list
opencode models | grep -E 'glm-5|kimi' # confirm the exact provider/model IDs

# Codex (used as the reviewer, and by /ce-work-beta)
codex --version
```

## 2. Install the skill (global, Claude Code)

```bash
bash install.sh
# installs to ~/.claude/skills/ce-work-opencode-beta
```

`ce-work-beta` and its Codex references are never touched — this is a separate command.

## 3a. Per-repo config (manual)

In each Compound Engineering repo, create/merge
`.compound-engineering/config.local.yaml` using
`ce-work-opencode-beta/templates/config.local.yaml`. Keep `work_delegate: codex`
so `/ce-work-beta` still uses Codex; the OpenCode keys drive `/ce-work-opencode-beta`.

## 3b. Per-repo config (automatic, optional)

`extras/ce-seed-codex-config.sh` is a SessionStart hook that seeds the dual-runner
config into any git repo that lacks one (idempotent; never overwrites; adds the
`.gitignore` entry). To enable globally:

```bash
mkdir -p ~/.claude/hooks
cp extras/ce-seed-codex-config.sh ~/.claude/hooks/
chmod +x ~/.claude/hooks/ce-seed-codex-config.sh
```

Then add a SessionStart hook entry in `~/.claude/settings.json`:

```json
{
  "hooks": {
    "SessionStart": [
      { "hooks": [ { "type": "command",
        "command": "bash \"$HOME/.claude/hooks/ce-seed-codex-config.sh\"",
        "timeout": 5 } ] }
    ]
  }
}
```

(Merge into any existing `SessionStart` array — don't replace it.)

## 4. Verify model IDs

The defaults assume:
- `zai-coding-plan/glm-5.2` — GLM-5.2 via Z.AI Coding Plan
- `kimi-for-coding/k2p7` — Kimi K2.7 Code

If `opencode models` shows different IDs on your machine, edit the config (or use a
per-run `model:<id>` override).

## Usage

```bash
/ce-work-beta path/to/plan.md                                   # Codex implementation
/ce-work-opencode-beta path/to/plan.md                          # OpenCode (GLM-5.2) + Codex review
/ce-work-opencode-beta path/to/plan.md model:kimi-for-coding/k2p7 reviewer:claude
```
