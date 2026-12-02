#!/usr/bin/env bash
# Stop hook: remind that the user's final step is /check, then rebuild, when
# .nix files under nix/ changed. Never blocks.
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" 2>/dev/null || exit 0
if git status --porcelain -- 'nix/*.nix' 2>/dev/null | grep -q .; then
  printf '%s\n' '{"systemMessage": "Nix files changed: final step is /check, then rebuild."}'
fi
exit 0
