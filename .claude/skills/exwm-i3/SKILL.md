---
name: exwm-i3
description: Work on the EXWM stack (Emacs as X window manager, programs/exwm, nix/assets/exwm, exwm-session) or the i3 stack (programs/i3, i3Lock, xautolock, picom). Use whenever the user mentions EXWM, i3, an X11 window manager, exwm-session, vterm-as-terminal, or why a sway bind/action does or doesn't exist under EXWM or i3, even if no host currently uses them.
---

# EXWM and i3

Neither stack has a host; `installer-exwmStack` and `installer-i3Stack` (eval-only systems in `installer/checks.nix`) keep them evaluating. Verify with `nix flake check --no-build`, never a build.

## EXWM architecture

- (`exwmStack`, `programs/exwm/`): Emacs as the X window manager, with sway's binds, menus in Emacs and an Emacs tab bar instead of waybar. LightDM runs `exwm-session`, which starts the regular Emacs (`programs.emacs` plus `elpaPackages.exwm`) with `-l ~/.emacs.d/exwm/init.el`, after the normal init. The elisp lives in `nix/assets/exwm/`; nix only writes data to the generated `my-exwm-nix.el` (`keybindings.nix` translates `swayBindingsData`, `exwm.nix` adds window rules from `wmWindowRules`' `exwm` criteria and bar settings). `nix/assets/emacs.d` knows nothing about EXWM, except that `post-init.el` skips package auto-updates when `EXWM_SESSION` is set. Global keys are super keys only; X windows run in line-mode (`C-c C-k` to char-mode, `s-<escape>` back), and terminals are vterm buffers (sway's `exec footclient` bind maps to vterm; no foot on EXWM hosts). Under EXWM the Emacs daemon doesn't autostart (the WM Emacs runs the server), and easysession uses a separate `exwm` session without frame restore.

## EXWM gotchas

**Under EXWM, Emacs is the session**: `kill-emacs` (logout) drops back to the LightDM greeter. `exwm-session` restarts Emacs after a crash (non-zero exit), keeping the X windows, but gives up after 3 crashes in a minute. EXWM needs an X11 Emacs, so `exwmStack` can't share a host with a Wayland stack (an assertion checks that `programs.emacs.package` isn't pgtk). `nix-add-package` and `claude-prompt` (`homeManager.claudeLaunchers`) ask with fuzzel and open a floating foot (sway). EXWM asks in the minibuffer, gets the targets and the prompt from `nix-add-package --list-targets` / `--print-prompt`, and runs claude in vterm. The scripts take foot from PATH (the stack installs it), not runtimeInputs.

## i3

i3 has no host (forge was removed) but stays as a stack. Its binds and modes are translated from `swayBindingsData` (`programs/i3/keybindings.nix`, which throws on a sway action it can't map), and it uses gammastep, the sway wallpaper (feh) and a blueman-applet service like sway. picom has no opacity rules: alacritty and Emacs make their own backgrounds translucent. The X11 session pieces both share (polkit agent, blueman-applet, xclip, maim screenshots, brightnessctl) are `homeManager.x11Base` (`programs/x11-base.nix`), imported by `homeManager.i3` and `homeManager.exwm`. `i3Lock` (`programs/screen-lock.nix`; HM from the stacks, the PAM entry as `nixos.i3Lock` from `nixos.i3`/`nixos.exwm`) locks at 20 min and sleeps laptops at 30 via xautolock's killer. Its session starts from LightDM via a `home-manager` session that runs the HM-generated `~/.hm-xsession` (`nixos.i3` + `xsession.enable` in `homeManager.i3`).
