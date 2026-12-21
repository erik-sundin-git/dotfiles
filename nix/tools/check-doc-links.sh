#!/usr/bin/env bash
# Fails when a relative markdown link `](path)` in the repo's docs points at a
# file or directory that doesn't exist (relative to the markdown file).
# External links (http, https, mailto) and pure #anchors are skipped, a
# trailing #anchor is stripped, and fenced code blocks are ignored.
# Usage: check-doc-links.sh [repo root], default the current directory.
set -euo pipefail
cd "${1:-.}"

files=()
for f in README.md AGENTS.md CLAUDE.md; do
  [ -f "$f" ] && files+=("$f")
done
for d in docs .claude; do
  [ -d "$d" ] && while IFS= read -r -d '' f; do files+=("$f"); done \
    < <(find "$d" -type f -name '*.md' -print0)
done

broken=0
for f in "${files[@]}"; do
  dir=$(dirname "$f")
  # Prints "line<TAB>target" for each link outside fenced code blocks
  while IFS=$'\t' read -r line target; do
    case $target in
      http://* | https://* | mailto:* | '#'*) continue ;;
    esac
    path=${target%%#*}
    path=${path#<}
    path=${path%>}
    [ -z "$path" ] && continue
    if [ ! -e "$dir/$path" ]; then
      echo "$f:$line: broken link: $target"
      broken=$((broken + 1))
    fi
  done < <(awk '
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    {
      s = $0
      while (match(s, /\]\([^) \t]+/)) {
        printf "%d\t%s\n", NR, substr(s, RSTART + 2, RLENGTH - 2)
        s = substr(s, RSTART + RLENGTH)
      }
    }' "$f")
done

if [ "$broken" -gt 0 ]; then
  echo "$broken broken link(s) in ${#files[@]} markdown files"
  exit 1
fi
echo "all links ok in ${#files[@]} markdown files"
