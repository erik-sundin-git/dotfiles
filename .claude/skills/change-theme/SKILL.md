---
name: change-theme
description: Switch a host to a different existing desktop theme, or turn the OLED (true black) variant on or off. Use whenever the user wants to change, switch, swap, try or preview a theme or color scheme on a machine ("put nomad on gruvbox", "use tokyonight on xps", "make specter OLED", "turn off oled", "what theme is xps using", "which themes are there"). To create a new theme or edit a theme's palette or knobs, use the add-theme skill instead.
---

# Change a host's theme

A host's theme is two Home Manager options, set in the host file inside
`home-manager.users.${config.systemConstants.userName}`:

```nix
selectedTheme = "gruvbox"; # a file name in nix/modules/theme/themes/, without .nix
oledTheme = true;          # optional, default false; works with any theme
```

`oledTheme` makes `background`, `superDark` and `cursorText` `#000000`, sets
opacity 1 with no blur, and replaces the sway/i3 wallpaper and the Emacs
background with black. It's defined in `nix/modules/theme/theme.nix`.
There are no `*-oled` theme files; don't create one.

## 1. Find out what's there

```bash
ls nix/modules/theme/themes/                 # available themes
grep -rn 'selectedTheme\|oledTheme' nix/modules/hosts   # what each host uses
```

A host that sets neither gets `onedark` (`defaultTheme` in `theme.nix`).
`live-iso/configuration.nix` also sets one; change it only if asked about the
ISO. If the user asks for a theme that has no file, stop and offer the
add-theme skill.

## 2. Check before editing

```bash
.claude/skills/add-theme/scripts/check-theme.sh [--oled] <theme> <host>
```

This evaluates the host with the theme forced, in about 10 s, without building
or switching. It prints the resolved palette, contrast of the pairs the UI
draws, and failed theme assertions (exit 1). Pass `--oled` when the result will
have `oledTheme = true`, because black backgrounds change the contrast. Mention
any `LOW` line to the user; it doesn't block the change.

## 3. Edit the host file

Change `selectedTheme` in `nix/modules/hosts/<host>/<host>.nix` (xps:
`hosts/xps/xps.nix`) where it already sits in the host's `home-manager.users.${config.systemConstants.userName}` block; if the
host has none, add it there, never at the NixOS level (the option lives in the
generic theme module that HM imports). Add or remove `oledTheme = true;` next
to it as asked. Remove a line rather than set `oledTheme = false`.

Hosts don't override theme knobs per host. If the user wants, say, no blur on
one machine only, ask whether to change the theme file (add-theme) instead.

## 4. Applying it

Don't run `rebuild` yourself: it changes the live desktop. Tell the user to run
`rebuild` (or `/check` first) and what to expect:

- sway reloads its config and HM restarts changed user services (waybar,
  dunst), so borders, bar and notifications switch at once.
- Already open foot windows keep their colors; restart the server for new
  ones: `systemctl --user restart foot`. Same for GTK/Qt apps and Firefox:
  they pick up the theme on their next start.
- Emacs always loads the `ef-bio` Emacs theme (`post-init.el`); the desktop
  theme only sets its font, opacity and (with OLED) the black background. The
  Emacs daemon needs a restart to see those.

Update the Hosts table in AGENTS.md if it names the host's theme (nomad's row
does), so the docs match.
