#!/usr/bin/env bash
# nixfmt, but only on .nix files whose committed (HEAD) version is already
# nixfmt-clean, or that are new. The hand-aligned keybinding tables are never
# reformatted. Takes files or directories; used by `nix fmt` and the Claude
# post-edit hook.
set -euo pipefail

files=()
for a in "$@"; do
  if [[ -d $a ]]; then
    while IFS= read -r -d '' f; do files+=("$f"); done \
      < <(find "$a" -name '*.nix' -not -path '*/nix/secrets/*' -print0)
  elif [[ $a == *.nix && -f $a ]]; then
    files+=("$a")
  fi
done

rc=0
for f in "${files[@]}"; do
  dir=$(dirname "$f")
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null || true)
  if [[ -n $top ]]; then
    rel=$(realpath --relative-to="$top" "$f")
    if git -C "$top" cat-file -e "HEAD:$rel" 2>/dev/null \
      && ! git -C "$top" show "HEAD:$rel" | nixfmt --check - >/dev/null 2>&1; then
      continue
    fi
  fi
  nixfmt -- "$f" || rc=1
done
exit "$rc"
