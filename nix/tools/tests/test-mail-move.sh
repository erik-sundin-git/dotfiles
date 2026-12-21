#!/usr/bin/env bash
# Regression test for nix/assets/mail/mail-move.sh, run by checks.mail-move
# (nix/modules/nix/flake/lint.nix) with
# notmuch and a fake maildir. Usage: test-mail-move.sh <path to mail-move>
set -euo pipefail
mm() { bash "$1" "${@:2}"; }; script=$1

tmp=$(mktemp -d)
export HOME=$tmp XDG_RUNTIME_DIR=$tmp/run NOTMUCH_CONFIG=$tmp/notmuch-config
mkdir -p "$XDG_RUNTIME_DIR"
mail=$HOME/Mail
cat >"$NOTMUCH_CONFIG" <<CFG
[database]
path=$mail
[user]
name=Test
primary_email=test@example.com
[new]
tags=
ignore=
CFG

# msg <folder> [filename suffix]: add a message, print its message id. Runs in
# a subshell, so the counter lives in a file.
echo 0 >"$tmp/counter"
msg() {
  local folder=$1 n suffix id
  n=$(($(<"$tmp/counter") + 1))
  echo "$n" >"$tmp/counter"
  suffix=${2-,U=$n}
  id="m$n@test"
  mkdir -p "$mail/proton/$folder/cur"
  printf 'From: a@example.com\nTo: b@example.com\nSubject: s%s\nMessage-ID: <%s>\nDate: Mon, 01 Jan 2024 00:00:00 +0000\n\nbody\n' \
    "$n" "$id" >"$mail/proton/$folder/cur/msg$n$suffix:2,S"
  echo "$id"
}
fail() {
  echo "FAIL: $*" >&2
  exit 1
}
count() { find "$mail/proton/$1" -type f 2>/dev/null | wc -l; }

d1=$(msg INBOX)
d2=$(msg Archive)
drafts=$(msg Drafts)
label=$(msg Labels/Foo)
unpaired=$(msg INBOX "")
keep=$(msg INBOX)
notmuch new >/dev/null
for id in "$d1" "$d2" "$drafts" "$label" "$unpaired"; do
  notmuch tag +deleted -- "id:$id"
done
notmuch tag +inbox -- "id:$keep"

# dry run: only the two paired INBOX/Archive messages are planned
out=$(mm "$script" --dry-run)
[[ $(wc -l <<<"$out") -eq 2 ]] || fail "dry run planned: $out"
grep -q 'INBOX/cur/.* -> proton/Trash/cur/' <<<"$out" || fail "no INBOX plan: $out"
grep -q 'Drafts\|Labels\|msg5' <<<"$out" && fail "excluded message planned: $out"
[[ $(count Trash) -eq 0 ]] || fail "dry run moved files"

# .no-move: nothing moves, the hold marker says why
touch "$mail/.no-move"
mm "$script" 2>/dev/null
[[ $(count Trash) -eq 0 ]] || fail ".no-move ignored"
[[ -e $XDG_RUNTIME_DIR/mail-move-held ]] || fail "no held marker for .no-move"
rm "$mail/.no-move"

# real run: two moves, UIDs stripped, excluded folders untouched
mm "$script" >/dev/null
[[ $(count Trash) -eq 2 ]] || fail "expected 2 moved files, got $(count Trash)"
find "$mail/proton/Trash" -name '*U=*' | grep -q . && fail "UID kept in Trash"
[[ $(count Drafts) -eq 1 && $(count Labels/Foo) -eq 1 ]] || fail "excluded folder touched"
[[ ! -e $XDG_RUNTIME_DIR/mail-move-held ]] || fail "held marker left after a clean run"

# the 25-move cap holds 26 moves back until forced
for _ in $(seq 26); do
  id=$(msg INBOX)
  ids+=("$id")
done
notmuch new >/dev/null
for id in "${ids[@]}"; do notmuch tag +deleted -- "id:$id"; done
before=$(count Trash)
mm "$script" >/dev/null 2>&1
[[ $(count Trash) -eq $before ]] || fail "cap did not hold the moves"
grep -q 'max 25' "$XDG_RUNTIME_DIR/mail-move-held" || fail "no held marker for the cap"
MAIL_MOVE_FORCE=1 mm "$script" >/dev/null
[[ $(count Trash) -eq $((before + 26)) ]] || fail "forced run did not move all"

echo "mail-move tests passed"
