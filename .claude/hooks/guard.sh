#!/usr/bin/env bash
# PreToolUse hook. Exit 2 (reason on stderr) blocks the call.
# Blocks: edits of nix/secrets/.gitattributes; edits of a git-crypt locked
# nix/secrets file (would corrupt the ciphertext); `git commit` while the
# pre-commit secret check fails; `nix flake update`; `git-crypt lock`.
input=$(cat)
get() { # get <jq path>
  if command -v jq >/dev/null; then
    printf '%s' "$input" | jq -r "$1 // empty"
  else
    printf '%s' "$input" | python3 -I -c '
import json,sys
d=json.load(sys.stdin)
for k in sys.argv[1].lstrip(".").split("."):
    d=(d or {}).get(k) if isinstance(d,dict) else None
print(d or "")' "$1"
  fi
}
block() { echo "guard: $1" >&2; exit 2; }

tool=$(get .tool_name)
root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}

case $tool in
  Edit | Write | MultiEdit)
    f=$(get .tool_input.file_path)
    [ -n "$f" ] || exit 0
    rel=$(realpath -m --relative-to="$root" "$f")
    case $rel in
      nix/secrets/.gitattributes)
        block "nix/secrets/.gitattributes decides what is encrypted; edit it by hand, not through Claude." ;;
      nix/secrets/*)
        if [ -f "$root/$rel" ] && head -c 10 "$root/$rel" | cmp -s - <(printf '\0GITCRYPT\0'); then
          block "$rel is git-crypt ciphertext (repo locked); editing would corrupt it. Ask the user to unlock: git-crypt unlock ~/.config/git-crypt/dotfiles.key"
        fi ;;
    esac
    ;;
  Bash)
    cmd=$(get .tool_input.command)
    case $cmd in
      *"nix flake update"*) block "nix flake update: the user updates flake.lock themselves." ;;
      *"git-crypt lock"*) block "git-crypt lock: never lock the repo from a session." ;;
    esac
    if [[ $cmd == *"git commit"* ]]; then
      hook=$root/.githooks/pre-commit
      if [ -x "$hook" ] && ! out=$(cd "$root" && "$hook" 2>&1); then
        block "git commit would stage secrets wrongly:"$'\n'"$out"
      fi
    fi
    ;;
esac
exit 0
