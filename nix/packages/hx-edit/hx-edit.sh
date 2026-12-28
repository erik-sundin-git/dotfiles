# shellcheck shell=bash
# hx-edit [--log DIR]            start HX Edit (installs it first if needed)
# hx-edit --install INSTALLER    install or upgrade from Line 6's Windows installer
#
# The Wine prefix is ~/.local/share/hx-edit/prefix. BRIDGE_DLL is set by
# package.nix.

data="${XDG_DATA_HOME:-$HOME/.local/share}/hx-edit"
export WINEPREFIX="$data/prefix"
# No winemenubuilder: Wine must not add menu entries or file associations
export WINEDLLOVERRIDES="winemenubuilder.exe=d;mscoree=d;mshtml=d"
export WINEDEBUG="${WINEDEBUG:--all}"
app="$WINEPREFIX/drive_c/Program Files (x86)/Line6/HX Edit"

die() {
  echo "hx-edit: $1" >&2
  notify-send -a "HX Edit" "HX Edit" "$1" 2>/dev/null || true
  exit 1
}

installer=""
daemon_args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --install)
      [ $# -ge 2 ] || die "--install needs the installer's path"
      installer="$2"
      shift 2
      ;;
    --log)
      [ $# -ge 2 ] || die "--log needs a directory"
      mkdir -p "$2"
      logdir="$(realpath "$2")"
      daemon_args+=(--log "$logdir/usb.log")
      export HXBRIDGE_LOG="Z:${logdir//\//\\}\\bridge.log"
      shift 2
      ;;
    *) die "usage: hx-edit [--log DIR] | --install INSTALLER" ;;
  esac
done

mkdir -p "$data"
exec 9>"$data/.lock"
flock -n 9 || die "HX Edit is already running"

if [ -z "$installer" ] && [ ! -f "$app/HX Edit.exe" ]; then
  for f in "$HOME"/Downloads/HX*Edit*.exe; do
    if [ -f "$f" ]; then installer="$f"; fi
  done
  [ -n "$installer" ] || die "HX Edit isn't installed. Download the Windows version from https://line6.com/software/ into ~/Downloads and start this again."
fi

if [ -n "$installer" ]; then
  [ -f "$installer" ] || die "no such installer: $installer"
  installer="$(realpath "$installer")"
  wineboot -u 9>&-
  # The licence is shown here; the installer's drivers are not used
  wine "$installer" 9>&- || echo "hx-edit: the installer returned an error, checking the result" >&2
  wineserver -w
  [ -f "$app/HX Edit.exe" ] || die "HX Edit was not installed in its default folder"
fi

# HX Edit asks for Arial and Verdana and draws nothing where they are missing
# (no preset, model or parameter names). Wine writes user.reg when it exits.
if ! grep -qs '^"Arial"="Liberation Sans"' "$WINEPREFIX/user.reg"; then
  fonts='HKCU\Software\Wine\Fonts\Replacements'
  wine reg add "$fonts" /v Arial /d "Liberation Sans" /f >/dev/null 9>&-
  wine reg add "$fonts" /v Verdana /d "DejaVu Sans" /f >/dev/null 9>&-
fi

# Our DLL forwards to the original under the name pthreadVC2_orig.dll. A
# (re)install puts the original back, so check on every start.
if ! cmp -s "$BRIDGE_DLL" "$app/pthreadVC2.dll"; then
  [ -f "$app/pthreadVC2.dll" ] || die "this HX Edit version has no pthreadVC2.dll, the USB bridge can't load"
  if ! grep -qa pthreadVC2_orig "$app/pthreadVC2.dll"; then
    mv -f "$app/pthreadVC2.dll" "$app/pthreadVC2_orig.dll"
  fi
  install -m644 "$BRIDGE_DLL" "$app/pthreadVC2.dll"
fi

node=""
for d in /sys/bus/usb/devices/*; do
  if [ "$(cat "$d/idVendor" 2>/dev/null)" = 0e41 ] && [ "$(cat "$d/idProduct")" = 4246 ]; then
    node="$(printf '/dev/bus/usb/%03d/%03d' "$(cat "$d/busnum")" "$(cat "$d/devnum")")"
  fi
done
[ -n "$node" ] || die "No HX Stomp found. Connect it over USB, turn it on and start HX Edit again."
[ -w "$node" ] || die "No permission to use the HX Stomp. Unplug its USB cable and plug it in again."

HXBRIDGE_TOKEN="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export HXBRIDGE_TOKEN
exec {port_fd}< <(exec hxusbd "${daemon_args[@]}" 9>&-)
daemon=$!
trap 'kill "$daemon" 2>/dev/null || true' EXIT
read -r -t 5 HXBRIDGE_PORT <&"$port_fd" || die "the USB bridge (hxusbd) didn't start"
export HXBRIDGE_PORT

cd "$app"
wine "HX Edit.exe" 9>&-
