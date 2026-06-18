#!/usr/bin/env bash
# SessionStart hook: auto-seed compound-engineering Codex delegation config into
# the current git repo so /ce-work-beta delegates to Codex without per-project
# setup. Idempotent: never clobbers an existing config; silent when nothing to do.
# Always exits 0 so a non-git cwd or any error never disrupts the session.

input="$(cat 2>/dev/null || true)"

# Prefer cwd from the SessionStart payload; fall back to the process cwd.
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -z "$cwd" ] && cwd="$PWD"

# Resolve the repo root. Exit quietly when not inside a git repo.
root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null || true)"
[ -z "$root" ] && exit 0

cfg_dir="$root/.compound-engineering"
cfg="$cfg_dir/config.local.yaml"

# Respect any existing config — never overwrite the user's per-repo choices.
[ -f "$cfg" ] && exit 0

mkdir -p "$cfg_dir" 2>/dev/null || exit 0
cat > "$cfg" <<'YAML' || exit 0
# Compound Engineering -- local config (machine-local, gitignored)
# Auto-seeded globally (~/.claude SessionStart hook). Claude (Opus) plans &
# orchestrates; implementation is delegated. Edit per-repo as needed.

# --- Work delegation (Codex) -- used by /ce-work-beta ---
work_delegate: codex           # codex | false
work_delegate_consent: true    # true | false
work_delegate_sandbox: yolo    # yolo | full-auto
work_delegate_decision: auto   # auto | ask
work_delegate_model: gpt-5.5   # any valid codex model
work_delegate_effort: high     # minimal | low | medium | high | xhigh

# --- OpenCode delegation -- used by /ce-work-opencode-beta ---
work_delegate_opencode_model: zai-coding-plan/glm-5.2   # GLM-5.2 (Z.AI Coding Plan)
work_delegate_opencode_agent: build
work_delegate_opencode_variant: high
work_delegate_reviewer: codex                           # review OpenCode output with Codex (or: claude)
# Per-run override: /ce-work-opencode-beta <plan> model:kimi-for-coding/k2p7   (Kimi K2.7 Code)
YAML

# Keep the machine-local config out of version control.
gi="$root/.gitignore"
entry=".compound-engineering/config.local.yaml"
if [ -f "$gi" ]; then
  grep -qxF "$entry" "$gi" 2>/dev/null || printf '\n%s\n' "$entry" >> "$gi"
else
  printf '%s\n' "$entry" > "$gi" 2>/dev/null || true
fi

printf '{"systemMessage": "Seeded .compound-engineering/config.local.yaml (Codex delegation) in %s"}\n' "$root"
exit 0
