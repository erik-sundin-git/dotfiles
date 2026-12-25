#!/usr/bin/env bash
# PostToolUse hook (Write/Edit/MultiEdit) for .nix files under nix/:
# - git-adds a new file, since flakes only see tracked files;
# - checks that the file parses and that deadnix finds nothing;
# - runs nixfmt through nix/assets/nixfmt-if-clean.sh (only when the
#   committed version is nixfmt-clean, so hand-aligned tables are left alone).
# A parse error, deadnix finding or nixfmt failure exits 2, which shows it to
# Claude.
set -euo pipefail
command -v jq >/dev/null || exit 0

f=$(jq -r '.tool_input.file_path // empty')
[[ $f == *.nix && -f $f ]] || exit 0
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}"
rel=$(realpath --relative-to=. "$f")
[[ $rel == nix/* && $rel != nix/secrets/* ]] || exit 0

if ! git ls-files --error-unmatch -- "$rel" >/dev/null 2>&1 \
  && ! git check-ignore -q -- "$rel"; then
  git add -- "$rel"
  echo "git add $rel (new file)"
fi

if command -v nix-instantiate >/dev/null; then
  if ! out=$(nix-instantiate --parse -- "$rel" 2>&1 >/dev/null); then
    echo "parse error in $rel:" >&2
    echo "$out" >&2
    exit 2
  fi
fi

if command -v deadnix >/dev/null; then
  if ! out=$(deadnix --fail -- "$rel" 2>&1); then
    echo "deadnix findings in $rel:" >&2
    echo "$out" >&2
    exit 2
  fi
fi

command -v nixfmt >/dev/null || exit 0
if ! out=$(bash nix/assets/nixfmt-if-clean.sh "$rel" 2>&1); then
  echo "nixfmt failed on $rel:" >&2
  echo "$out" >&2
  exit 2
fi
