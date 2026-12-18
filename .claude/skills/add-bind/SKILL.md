---
name: add-bind
description: Add, change or remove a keybinding (sway, and through it EXWM and i3), a bind mode, or a bind's help text. Use whenever the user wants a new shortcut, remaps a key, adds a mod+key launcher, says a bind conflicts or "doesn't exist", or edits the sway-help cheatsheet.
---

# Add a keybinding

`programs/wm-bindings/bindings-data.nix` (`homeManager.swayBindings`, `_module.args.swayBindingsData`) is the **single source of truth**. `programs/swayfx/keybindings.nix`, `modes.nix` and the `sway-help` cheatsheet (`programs/swayfx/help-osd.nix`, mod+F1) all derive from it, so you never edit those for a plain bind. The binds are set at normal priority, which drops all of HM's default sway binds: a bind missing from the data doesn't exist.

## Steps

1. Pick the section in `swayBindingsData.sections` (or `laptopSection` for laptop-only binds; media keys use `mod = false`). A bind is `{ key = "Shift+a"; action = "exec nix-add-package"; desc = "Add nix package"; }`; `mod ? true` prefixes the sway modifier, `mod = false` is a raw key (XF86*, Print).
2. For a **modal** bind, edit `modes` in the same file (`entryKey`, optional `entryMod`, then the mode's binds). `Escape` and `space` leave every mode and are reserved there.
3. **No duplicates**: the module asserts that no key is bound twice, globally (including every mode's entry key) and within a mode. A failing assertion names the keys (`swayBindingsData binds a key twice`). Grep the data for the key first.
4. **New action** (an action string not used by any existing bind):
   - EXWM: add a mapping in `programs/exwm/keybindings.nix`. It throws `no translation for sway action '...'`, or `runs a Wayland-only tool` for Wayland-only commands; map those to an Emacs equivalent or an X tool.
   - i3: add it in `programs/i3/keybindings.nix` (throws `no X11 mapping for sway action` / `unknown sway action`). Non-exec commands with the same meaning in i3 are listed near the top.
   The `installer-exwmStack` and `installer-i3Stack` checks fail until both have a mapping, even though no host uses them.
5. The `desc` is what shows in the cheatsheet and the mode popup; keep it short. Wrap `exec` helpers that need scripts into `programs/` modules rather than long inline shell.
6. Don't run flake checks mid-task. Tell the user to run `/check`, then `rebuild` (sway reloads with mod+Shift+c).
