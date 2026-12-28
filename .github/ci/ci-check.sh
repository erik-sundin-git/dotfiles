#!/usr/bin/env bash
# Reproduce CI's eval.yml locally: copy the working tree's tracked files into
# a temp dir, swap the git-crypt secrets for their stubs, build the stylix
# palettes and run `nix flake check --no-build` there. Needs the repo unlocked (the encrypted
# files are swapped by the stubs, so a locked repo works as well).
# DRY_RUN=1 (or --dry-run) stops before the flake check.
set -euo pipefail
dry=${DRY_RUN:-}
[ "${1:-}" = --dry-run ] && dry=1
root=$(git rev-parse --show-toplevel)
cd "$root"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Tracked files (and new staged ones), as they are in the working tree.
git ls-files -z --cached --others --exclude-standard | while IFS= read -r -d '' f; do
  [ -e "$f" ] && printf '%s\0' "$f"
done | xargs -0 cp --parents -t "$tmp"

cd "$tmp"
git init -q
git add -A
git -c user.name=ci -c user.email=ci@localhost commit -qm snapshot --no-verify

# stub-secrets.sh expects ciphertext; with an unlocked repo the plaintext has
# no GITCRYPT header, so re-stub unconditionally here.
# shellcheck source=.github/ci/secrets-lib.sh
. .github/ci/secrets-lib.sh
for f in $(git ls-files nix/secrets); do
  name=$(basename "$f")
  [ "$(secrets_kind "$name")" = git-crypt ] || continue
  stub=$(secrets_stub "$name")
  [ -f "$stub" ] || { echo "ci-check: $stub is missing" >&2; exit 1; }
  cp "$stub" "$f"
done
git add -A

if [ -n "$dry" ]; then
  echo "ci-check: dry run, prepared $tmp (secrets stubbed), skipping flake check"
  ls nix/secrets
  exit 0
fi
.github/ci/build-palettes.sh
nix flake check --no-build
