# The desktop

What you see after logging in to one of the desktop hosts, how the pieces fit
together, and where to change them. For how modules and hosts are wired, see
[architecture.md](architecture.md); for which host runs what, see
[hosts-and-installing.md](hosts-and-installing.md); for rebuilding and
day-to-day upkeep, see [operations.md](operations.md).

Paths below are links into the repo. Most desktop code lives in
[`nix/modules/programs/`](../nix/modules/programs/).

## Window manager stacks

A *stack* bundles one window manager with everything that belongs to it
(bar, launcher, terminal, lock screen, notifications). A host imports exactly
one stack next to its profile, and the stack adds its Home Manager half
itself. The stacks live in [`nix/modules/stacks/`](../nix/modules/stacks/).

| Stack | Session | Used by | What comes with it |
|-------|---------|---------|--------------------|
| [`swayfxStack`](../nix/modules/stacks/swayfx-stack.nix) | Wayland | nomad, specter, xps | SwayFX, greetd, foot, fuzzel, waybar, swaylock/swayidle, dunst, gammastep, swayimg |
| [`xfceStack`](../nix/modules/stacks/xfce-stack.nix) | X11 | ether (VM, via `vmProfile`) | XFCE, LightDM, alacritty |
| [`i3Stack`](../nix/modules/stacks/i3-stack.nix) | X11 | no host | i3, LightDM, alacritty, polybar, picom, i3lock, dunst, gammastep |
| [`exwmStack`](../nix/modules/stacks/exwm-stack.nix) | X11 | no host | Emacs as the window manager, LightDM, i3lock, dunst, gammastep |

**Why SwayFX.** It is sway (a tiling Wayland compositor with i3's model)
plus eye candy: rounded corners, blur, dimming of unfocused windows. Those
effects are driven by the theme, so a flat theme turns them off again.

**Why keep the others.** XFCE is the simple, mouse-friendly choice for a VM.
i3 and EXWM have no host right now but are kept working: both read the same
keybinding data as sway, so they stay in sync for free, and the installer can
still offer them. Eval-only checks (`installer-i3Stack`, `installer-exwmStack`)
make sure they keep evaluating. EXWM runs Emacs as the X window manager, and
logging out of Emacs ends the session. Details for both are in the
[`exwm-i3` skill](../.claude/skills/exwm-i3/SKILL.md).

**NVIDIA.** sway refuses the proprietary NVIDIA driver unless told otherwise.
[`swayfx.nix`](../nix/modules/programs/swayfx/swayfx.nix) asserts against
that combination; xps opts out with `--unsupported-gpu` and renders on the
Intel iGPU.

## Login

| Session type | Display manager | Source |
|--------------|-----------------|--------|
| sway | greetd + tuigreet (text greeter on the console) | [`greetd.nix`](../nix/modules/programs/greetd.nix) |
| X11 stacks | LightDM, GTK greeter in the current theme | [`lightdm.nix`](../nix/modules/programs/lightdm.nix) |

tuigreet shows the time, remembers the last user and starts `sway`. greetd
also unlocks the GNOME keyring at login, which matters on hosts that store
passwords there. As a fallback, logging in on tty1 from a plain console also
runs `sway` (from `bash.profileExtra` in `swayfx.nix`).

The LightDM greeter runs before any user session, so it can't read the user's
GTK config. `lightdm.nix` builds a copy of the GTK theme with the palette baked
in, and uses the wallpaper as the background.

Changing or swapping the display manager kills the running session during a
`switch`. Apply such changes with `rebuild boot` and reboot.

## On screen (sway)

### Bar: waybar

[`waybar.nix`](../nix/modules/programs/waybar.nix) puts one bar at the
bottom. Left: workspaces, the current bind mode (resize, power, ...) and the
tray. Right, in order:

| Module | Shows | Notes |
|--------|-------|-------|
| idle inhibitor | an on/off icon | Click to stop swayidle locking/blanking, e.g. while watching a video |
| mpris | what mpv plays | Hidden when nothing plays; browsers are ignored |
| network | `W: <ssid>` or `E: <ip>` | |
| battery | charge and state | Laptops only |
| disk, memory | free disk, used RAM | |
| custom/updates | package icon + a count | See below |
| custom/ai-usage | Claude or Codex subscription usage | Click to switch between them; only those installed |
| clock | `YYYY-MM-DD HH:MM` | |
| temperature | CPU temperature | Only when the host sets `systemConstants.thermalZonePath` |

**Updates count.** A user timer, `updates-check` (in
[`flake-tools.nix`](../nix/modules/nix/nh/flake-tools.nix)), runs five
minutes after login and then hourly. It evaluates this host against the
*latest* version of every flake input, without writing `flake.lock` and
without building anything, and compares the result with the running system.
The bar shows how many installed packages would change version; the tooltip
lists them (`old -> new`) and when the check ran. Waybar only reads the cached
result, so the bar itself stays cheap. A failed run (offline) keeps the last
number. Run `updates` in a terminal for the same list on demand. Nothing is
updated automatically: bumping `flake.lock` is a manual step (see
[operations.md](operations.md)).

**Claude usage.** [`claude-usage`](../nix/packages/claude-usage/package.nix)
asks Claude's usage endpoint every five minutes using Claude Code's own login
token, and colors the module yellow or red as limits get close. It hides
itself when not logged in, shows `?` when the token has expired, and marks the
last good reading as stale when the endpoint is rate-limiting.

**Codex usage.** Clicking the module switches it to Codex and back; the choice
is remembered. [`codex-usage`](../nix/packages/codex-usage/package.nix) asks
`codex app-server` for the 5-hour and weekly limits, using Codex's own login.
Both show session · weekly in percent, with the reset times in the tooltip.

Waybar restarts itself if killed (for instance by earlyoom), so the bar doesn't
silently vanish for the rest of the session.

### Launcher: fuzzel

`mod+d` opens [fuzzel](../nix/modules/programs/fuzzel.nix), which lists
desktop applications. It also serves as the "dmenu" for the cheatsheet, the
audio picker and the Claude launchers. Colors, rounding and the font follow
the theme; with a blurred theme the launcher is blurred too.

### Terminal: foot

`mod+Return` opens a `footclient` window. [foot](../nix/modules/programs/foot.nix)
runs as a server tied to the sway session, so fonts and the renderer are
already loaded and new windows appear instantly. The catch: every window lives
in that one server process, so killing it closes them all; earlyoom is told to
leave it alone. `TERM` is set to `xterm-256color` because foot's own terminfo
is missing on most remote machines.

The X11 stacks use alacritty instead; EXWM uses vterm inside Emacs.

### Notifications and OSD

[dunst](../nix/modules/programs/dunst.nix) shows notifications in the theme's
colors. Critical ones stay until dismissed and play a warning sound.
Volume and brightness keys show a small bar (wob) at the bottom of the screen,
fed by an `osd` helper in
[`help-osd.nix`](../nix/modules/programs/swayfx/help-osd.nix).

### Lock, idle and sleep

[`screen-lock.nix`](../nix/modules/programs/screen-lock.nix) sets up
swaylock (swaylock-effects) and swayidle on sway, and i3lock-color with
xss-lock/xautolock on X11, with the same timings:

| Idle for | What happens |
|----------|--------------|
| 20 min | Lock |
| 21 min | Screens off (sway) |
| 30 min | Sleep (laptops only) |

`mod+Ctrl+l` locks by calling `loginctl lock-session`, which swayidle picks
up; the screen also locks before every suspend.

Two per-host switches in
[`common-config.nix`](../nix/modules/profiles/common-config.nix) shape this:

- `commonConfig.stayAwakeOnAc` (nomad, xps): on AC power the machine still
  locks, but the screens stay on, it never idle-sleeps, and closing the lid
  does nothing. Handy when docked.
- `commonConfig.suspendThenHibernate` (nomad): lid close and idle sleep
  suspend first and hibernate after two hours, to the disk swap partition.
  It is opt-in because hibernate has to be tested per machine.

On a docked laptop with the lid shut, sway turns the internal panel off so
workspaces move to the external monitor.

### Screenshots

| Key | Result |
|-----|--------|
| `Print` | Select an area |
| `mod+Print` | The focused monitor |

Either way the image lands in `~/Pictures/Screenshots/` (timestamped), is
copied to the clipboard, and a notification shows the path. The scripts are
`screenshot-area` and `screenshot-full`, with the same names on Wayland
([`wayland-base.nix`](../nix/modules/programs/swayfx/wayland-base.nix)) and X11
([`x11-base.nix`](../nix/modules/programs/x11-base.nix)) so the binds don't
care which WM runs.

### Night light: gammastep

[gammastep](../nix/modules/programs/gammastep.nix) warms the screen
(6500 K by day, 2500 K at night) on fixed times, 07:00 and 21:00, rather than
from a location. `mod+o g` toggles it off and on.

## Audio

All desktops run **PulseAudio, on purpose**, not PipeWire
([`pulseaudio.nix`](../nix/modules/programs/audio/pulseaudio.nix)). The
trade-off is known: without PipeWire, Wayland screen sharing doesn't work, and
the wlr portal is switched off because it crash-loops without PipeWire.

- `pulsemixer` is the mixer (terminal UI).
- `mod+o a` / `mod+o m` run `audio-device output|input`
  ([`audio.nix`](../nix/modules/programs/audio/audio.nix)): pick a speaker or
  microphone in fuzzel, and it becomes the default *and* running streams move
  to it (PulseAudio's own set-default leaves them where they were).
- Media keys control volume (with the OSD) and the last-used player through
  playerctl.

## Apps worth knowing

- **Firefox** ([`firefox/`](../nix/modules/programs/browsers/firefox/)) is the
  default browser, fully declared: search engines (Startpage by default, plus
  `@no` for Nix packages and other keyword shortcuts), privacy prefs,
  extensions (uBlock Origin, Bitwarden, Dark Reader, Vimium, SponsorBlock,
  Consent-O-Matic and a few more), and a `userChrome.css` that recolors the
  compact dark theme from the current palette and trims the toolbar. Dark
  Reader settings in the palette are written to
  `~/.config/darkreader/settings.json` for a one-time manual import.
- **Emacs** ([`emacs.nix`](../nix/modules/programs/emacs/emacs.nix), config in
  [`nix/assets/emacs.d/`](../nix/assets/emacs.d/)). On sway it is the
  pure-GTK build and runs as a daemon started with the sway session, so it
  sees the Wayland environment. The font and colors come from the theme.
- **Mail** (nomad only): Proton Mail read in Emacs. Proton Mail Bridge exposes
  the account over local IMAP/SMTP, mbsync syncs it into a Maildir, notmuch
  indexes and tags it, and msmtp sends. `mod+m` jumps to a dedicated `mail`
  workspace. The setup and its staged rollout are in the
  [`mail` skill](../.claude/skills/mail/SKILL.md) and
  [`programs/mail/`](../nix/modules/programs/mail/).
- **YouTube in Emacs** (hosts with `emacsYoutube`): a subscription feed played
  in mpv, with a sway `mod+y` mode as a remote control
  ([`youtube.nix`](../nix/modules/programs/emacs/youtube.nix)).
- **Claude launchers**: `mod+c` asks Claude a quick question, and
  `mod+Shift+a` asks for a package name and target file, then opens Claude in
  a floating terminal to make the edit
  ([`launchers.nix`](../nix/modules/programs/claude/launchers.nix)).
- Smaller defaults: Thunar for files, swayimg for images, zathura for PDFs
  (on hosts that import it), `nmtui` for networking.

## Gaming

Hosts that import `gaming` (nomad and xps) get, from
[`programs/gaming/`](../nix/modules/programs/gaming/): Steam with gamemode,
the latest kernel (unless the host pins another), wine, Prism Launcher with a
GT New Horizons entry, GeForce NOW as a flatpak, the Bolt launcher
for RuneScape, and Battle.net through umu-launcher with GE-Proton. Bolt and
Battle.net each have an on/off option (`gaming.boltLauncher`,
`gaming.battlenet`); nomad turns Battle.net off. The setup is deliberately
Steam-first, without Lutris, Heroic or Bottles.

## Keybindings

One file defines every bind:
[`wm-bindings/bindings-data.nix`](../nix/modules/programs/wm-bindings/bindings-data.nix).
The sway config, the mode popups and the in-session cheatsheet are generated
from it, and the EXWM and i3 modules translate the same data. There are no
hidden defaults: a bind that isn't in the file doesn't exist.

**Cheatsheet:** press `mod+F1` (or run `sway-help`). It opens a fuzzel list of
every bind and mode on this host, including laptop-only keys and extra modes
such as YouTube. It is read-only; Escape closes it.

`mod` is the Super (Windows) key.

| Keys | Action |
|------|--------|
| `mod+Return` | Terminal (footclient) |
| `mod+Shift+Return` | Firefox |
| `mod+d` | App launcher (fuzzel) |
| `mod+Shift+q` | Close the focused window |
| `mod+h/j/k/l` or arrows | Move focus |
| `mod+Shift+h/j/k/l` or arrows | Move the window |
| `mod+Ctrl+Shift+Left/Right` | Move the workspace to the left/right monitor |
| `mod+1`..`9`, `mod+0` | Go to workspace 1-10 |
| `mod+Shift+1`..`0` | Send the window to that workspace |
| `mod+m` / `mod+Shift+m` | Mail workspace / send the window there |
| `mod+b` / `mod+v` | Split horizontally / vertically |
| `mod+w` / `mod+s` / `mod+t` | Tabbed / stacking / back to split layout |
| `mod+f` | Fullscreen |
| `mod+Shift+space` | Float or tile the window |
| `mod+minus` / `mod+Shift+minus` | Show the scratchpad / move a window to it |
| `mod+Ctrl+l` | Lock |
| `mod+Shift+c` | Reload the sway config |
| `mod+c` / `mod+Shift+a` | Ask Claude / add a package with Claude |
| `mod+Shift+r` | Rebuild in the background, then ask for the sudo password to activate |
| `Print` / `mod+Print` | Screenshot area / focused monitor |
| `mod+F1` | Cheatsheet |

Modes are entered with one key, show a popup listing their keys, and are left
with Escape or Space:

| Entry | Mode | Keys inside |
|-------|------|-------------|
| `mod+r` | Resize | `h/j/k/l` resize (stays in the mode while you hold keys) |
| `mod+Shift+p` | Power | `h` hibernate, `r` reboot, `s` shut down, `e` log out |
| `mod+o` | Options | `v` VPN, `g` gammastep, `b` Bluetooth, `a` audio output, `m` microphone |
| `mod+i` | Launch | `e` Emacs |
| `mod+y` | YouTube | Player controls (hosts with `emacsYoutube` only) |

**Changing a bind.** Edit `bindings-data.nix`: each bind is
`{ key; action; desc; }`, where `desc` is the text in the cheatsheet, and
`mod = false` marks a raw key such as a media key. The build refuses a key
bound twice, and a new kind of action also needs a translation for EXWM and
i3, which a check enforces. The full walk-through is the
[`add-bind` skill](../.claude/skills/add-bind/SKILL.md). After a rebuild,
`mod+Shift+c` reloads sway.

## Themes

One palette themes the whole desktop: sway borders and effects, waybar,
fuzzel, foot, dunst, the lock screen, GTK/Qt, the LightDM greeter, Firefox and
Emacs. Each theme is one file in
[`nix/modules/theme/themes/`](../nix/modules/theme/themes/):

| Theme | Look |
|-------|------|
| `onedark` | The default: sharp corners, translucent with blur |
| `catppuccin` | Catppuccin Mocha, rounded and opaque |
| `ef-bio` | The palette of the Emacs theme of the same name, so desktop and Emacs match; flat and square |
| `gruvbox` | Gruvbox dark, slightly rounded, opaque |
| `tokyonight` | Tokyo Night, rounded and translucent |
| `retro-synth` | Original 80s synthwave neon, rounded glass |
| `retro-pc` | Original DOS/VGA text-mode look: navy, square, opaque |
| `stylix` | Generated from a wallpaper (see below) |

Besides 21 colors, a theme sets a few knobs that the compositor and apps read:
`accent`, `rounding`, `gaps`, `opacity`, `blur`, `dimInactive` and
`fontFamily` (see [`theme.nix`](../nix/modules/theme/theme.nix)). Setting
`opacity` below 1 also turns on dimming of unfocused windows unless the theme
says otherwise.

**Switching.** Themes are chosen per host, in the host's
`home-manager.users.${config.systemConstants.userName}` block, then applied with a rebuild:

```nix
selectedTheme = "catppuccin";
oledTheme = true;   # optional
```

Today nomad uses `ef-bio`, xps `catppuccin` with `oledTheme`, specter and ether the
default. `oledTheme` works with any theme: it forces a true-black background,
opaque windows, no blur and a black desktop instead of the wallpaper, so
those pixels are off on an OLED panel while the accents keep the theme's look.
The [`change-theme` skill](../.claude/skills/change-theme/SKILL.md) covers
this.

**Theme from a wallpaper.** Put an image at
`nix/assets/wallpapers/stylix/wallpaper.<ext>` (there is one already),
`git add` it, and select `stylix`. Stylix derives a palette from the image at
evaluation time and [`themes/stylix.nix`](../nix/modules/theme/themes/stylix.nix)
maps it onto the same palette keys, so the existing modules do the theming;
stylix's own app integrations are turned off because they would fight with
them. The image also becomes the wallpaper. See
[`theme/stylix.nix`](../nix/modules/theme/stylix.nix).

**Adding a theme.** Add `themes/<name>.nix` setting the palette and knobs
under `mkIf (selectedTheme == "<name>")`; the file name *is* the theme name,
and the installer picks it up too. A theme missing a color fails with an
assertion naming the missing keys. The
[`add-theme` skill](../.claude/skills/add-theme/SKILL.md) walks through it,
including previewing a theme without switching to it.
