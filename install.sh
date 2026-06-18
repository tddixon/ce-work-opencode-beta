#!/usr/bin/env bash
set -euo pipefail
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
mkdir -p "$TARGET"
if [ -d "$TARGET/ce-work-opencode-beta" ]; then
  backup="$TARGET/ce-work-opencode-beta.backup.$(date +%Y%m%d-%H%M%S)"
  echo "Backing up existing ce-work-opencode-beta to $backup"
  cp -a "$TARGET/ce-work-opencode-beta" "$backup"
fi
rm -rf "$TARGET/ce-work-opencode-beta"
cp -a "$SRC_DIR/ce-work-opencode-beta" "$TARGET/ce-work-opencode-beta"
echo "Installed ce-work-opencode-beta to $TARGET/ce-work-opencode-beta"
echo
if command -v opencode >/dev/null 2>&1; then
  echo "OpenCode: $(opencode --version 2>/dev/null || true)"
else
  echo "OpenCode not found. Install with: npm install -g opencode-ai@latest"
fi
if command -v codex >/dev/null 2>&1; then
  echo "Codex: $(codex --version 2>/dev/null || true)"
else
  echo "Codex not found. Install/configure separately if you want Codex review."
fi
