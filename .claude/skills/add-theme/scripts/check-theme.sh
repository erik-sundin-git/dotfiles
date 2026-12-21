#!/usr/bin/env bash
# Evaluate a theme on a host without switching to it, then report missing keys,
# failed theme assertions and weak contrast between the pairs the UI draws.
# Usage: check-theme.sh [--oled] <theme-name> [host]   (host defaults to nomad)
# --oled checks the theme with oledTheme = true; without it, oledTheme = false.
set -euo pipefail

oled=false
if [[ "${1:-}" == "--oled" ]]; then oled=true; shift; fi
name="${1:?usage: check-theme.sh [--oled] <theme-name> [host]}"
host="${2:-nomad}"
repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
file="$repo/nix/modules/theme/themes/$name.nix"

[[ -f "$file" ]] || { echo "no such theme file: $file" >&2; exit 1; }
# getFlake only sees git-tracked files; an untracked theme isn't in the enum.
git -C "$repo" ls-files --error-unmatch "$file" >/dev/null 2>&1 \
  || { echo "$file is not git-tracked; run: git add $file" >&2; exit 1; }

json="$(cd "$repo" && nix eval --impure --json --expr "
let
  flake = builtins.getFlake (toString ./.);
  sys = flake.nixosConfigurations.$host.extendModules {
    modules = [ ({ config, lib, ... }: { home-manager.users.\${config.systemConstants.userName} = { selectedTheme = lib.mkForce \"$name\"; oledTheme = lib.mkForce $oled; }; }) ];
  };
  hm = sys.config.home-manager.users.\${sys.config.systemConstants.userName};
in {
  theme = hm.theme;
  failed = map (a: a.message) (builtins.filter (a: !a.assertion) hm.assertions);
}")"

python3 -I - "$json" <<'PY'
import json, sys

data = json.loads(sys.argv[1])
t, failed = data["theme"], data["failed"]

def lum(h):
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)

def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)

print("resolved theme:")
for k in sorted(t):
    print(f"  {k:17} {t[k]}")

# (text, background, why, minimum) — pairs that appear as text-on-surface in the UI.
pairs = [
    ("foreground", "background", "main text", 7.0),
    ("foreground", "black", "text on raised surfaces (tabs, header bars)", 4.5),
    ("foreground", "superDark", "text in fields, sidebars, waybar", 4.5),
    ("background", "accent", "text on accent (focused workspace, selections)", 4.5),
    ("urgentForeground", "red", "urgent title bars", 3.0),
    ("brightBlack", "background", "muted text (comments, unfocused labels)", 2.5),
    ("cursorText", "cursor", "text under the cursor", 4.5),
]
warn = 0
print("\ncontrast:")
for fg, bg, why, need in pairs:
    if not (t.get(fg) and t.get(bg)):
        continue
    r = ratio(t[fg], t[bg])
    ok = r >= need
    warn += not ok
    print(f"  {'ok  ' if ok else 'LOW '} {r:5.2f} (want >= {need}) {fg} on {bg}: {why}")

if failed:
    print("\nFAILED assertions:")
    for m in failed:
        print("  " + m)
    sys.exit(1)
print(f"\nno assertion failures; {warn} low-contrast pair(s)")
PY
