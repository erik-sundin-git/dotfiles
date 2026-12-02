---
name: add-theme
description: Add a new desktop color theme to these dotfiles (a `nix/modules/system-constants/themes/<name>.nix` file), check it on a host without switching to it, and optionally select it on a host. Use whenever the user wants a new theme, color scheme or palette (for example "add a nord theme", "make a theme from rose-pine", "port my Emacs/vim/terminal colors to the desktop", "can we get dracula colors"), or wants to change an existing theme's palette or its style knobs (accent, rounding, gaps, opacity, blur, font).
---

# Add a theme

A theme here is one file in `nix/modules/system-constants/themes/`. `theme.nix`
builds the `selectedTheme` enum from the file names in that directory, so the
new file *is* the registration. Nothing else needs to list it: the installer
picks themes up automatically. Read `nix/modules/system-constants/theme.nix`
for the option definitions if anything below seems unclear.

## 1. Pin down the inputs

- **Name**: lowercase kebab-case (`rose-pine`). It becomes both the file name
  and the enum value, and the two must match.
- **Source palette**: an upstream theme (a nvim, alacritty or Emacs theme), a
  list of hex colors, or an existing theme to derive from. Get the real hex
  values from the upstream source, for example its alacritty/kitty/foot
  "extras" file through web-fetch. Don't reproduce palettes from memory: a
  slightly wrong hex is invisible in review and only shows up on screen.
- **Style knobs** (all optional, defaults in parentheses): `accent` (blue),
  `rounding` (0), `gaps` (0), `opacity` (1.0), `blur` (false), `dimInactive`
  (0.1 when opacity < 1), `fontFamily` (JetBrainsMono Nerd Font),
  `urgentForeground` (background). Ask only if the user has a preference; else
  pick something that suits the theme and say what you picked.

## 2. Map the palette onto the 21 required keys

These keys are required, and an assertion names any that are missing:
`background superDark foreground cursor cursorText`, the eight terminal colors
`black red green yellow blue magenta cyan white`, and the eight `bright*`
variants.

The keys are also UI roles, not only terminal colors, so map by role:

| key | where it shows up | guidance |
|---|---|---|
| `background` | main window background | upstream bg |
| `superDark` | text fields, sidebars, waybar | darker than background (upstream bg_dark / crust); may equal background |
| `black` | **raised surfaces**: selected tabs, GTK header bars, inactive borders, also foot `regular0` | lift it to a visible surface color (upstream surface/bg_alt/terminal_black), not the bg itself, as tokyonight and ef-bio do |
| `brightBlack` | muted text: comments, unfocused labels, Qt disabled text | upstream comment/overlay color |
| `white` | dim foreground | upstream fg_dark / subtext |
| `accent` | focused borders, active workspace, selections, focus rings, prompt directory | must stand out from background *and* from the dominant hue; tokyonight uses magenta because its UI is already blue |
| `cursorText` | text under the block cursor | usually background |
| `urgentForeground` | text on red urgent title bars | override only if background is unreadable on the theme's red |

For a light theme, the same roles apply with the brightness flipped:
`superDark` is then the *lighter or darker* sidebar shade upstream uses, and
`black` is a slightly darker surface than `background`.

## 3. Write the file

Copy the shape of the existing themes (`tokyonight.nix` is a good model):

```nix
{ ... }:

# <Display name> — <upstream URL>
# <one or two lines on the mapping: where the colors came from, what was lifted or changed>
{
  flake.modules.generic.theme =
    { lib, config, ... }:
    {
      config.theme = lib.mkIf (config.selectedTheme == "<name>") {
        # Accent: <color> — <why>
        accent = "#rrggbb";

        # Shape/opacity: <one-line intent>
        rounding = 0;
        gaps = 0;
        opacity = 1.0;
        blur = false;

        background = "#rrggbb"; # <upstream palette name>
        # ...all 21 keys, each hex commented with its upstream name when it has one
      };
    };
}
```

Every value is `#rrggbb` (six hex digits; no alpha, no shorthand), because the
option type rejects anything else. Keep the upstream names in comments: they're
the only way to later check or update the mapping. Then `git add` the file.
Flakes only see tracked files, so an untracked theme isn't in the enum and
selecting it fails with a confusing enum error.

## 4. Check it

```bash
.claude/skills/add-theme/scripts/check-theme.sh <name> [host]
```

This evaluates the host (default nomad) with the theme forced, about 10 s. It
doesn't build or switch. It prints the resolved palette, the contrast ratios of
the pairs the UI actually draws, and any failed theme assertions (exit 1). A
`LOW` contrast line is a judgment call, not a failure: fix it when the pair is
main text or text on the accent, and mention it otherwise. This is a narrow
check of one theme, so it's fine to run even though the full `nix flake check`
is left to the user at the end.

## 5. Use it (only if asked)

Hosts select a theme inside Home Manager, in `home-manager.users.erik`:
`selectedTheme = "<name>";` (nomad.nix and xps.nix set it there; hosts without
it get `onedark`). Change a host only when the user asks to switch to the new
theme, and don't run `rebuild` yourself: switching changes the user's live
desktop, so leave that to them.

Finally, add the theme to the list in CLAUDE.md's **Theme system** paragraph
("onedark, catppuccin, …"), so the docs keep matching the directory.

## Changing an existing theme

The same steps apply: edit the file in place, keep the upstream comments
accurate, and rerun `check-theme.sh`. Renaming a theme means renaming the file
and the `mkIf` string together, and updating every `selectedTheme = "<old>"`
(use `grep -rn 'selectedTheme' nix/modules`, which also matches the live ISO).
