@AGENTS.md

# CLAUDE.md

Claude-specific detail on top of the shared guidance in AGENTS.md (repo, hosts, commands, layout, conventions, secrets rules). Paths follow the convention stated there. Module-level detail lives in each file's header comment and in the skills; this file keeps the map and the rules that always hold.

## Git

When the user says "push", commit all pending changes as one or more logically grouped commits and push to the remote.

## Claude setup (`.claude/`)

- Hooks: `nix-post-edit.sh` (PostToolUse) git-adds new `.nix` files under `nix/`, checks the edited file with `nix-instantiate --parse` and deadnix (when on PATH), and runs `nix/tools/nixfmt-if-clean.sh`. `guard.sh` (PreToolUse) blocks edits to `nix/secrets/.gitattributes` or to locked ciphertext, `git commit` while `.githooks/pre-commit` fails, `nix flake update` and `git-crypt lock`. It matches the command text, so a heredoc containing those words is blocked too; write such text with Write. `stop-reminder.sh` (Stop) reminds about `/check` when `.nix` files changed.
- Shared permissions are in `settings.json`; `nh os switch/boot` and `rebuild` ask first. `/check` runs eval + deadnix like `eval.yml`; `/check ci` runs `.github/ci/ci-check.sh`, which reproduces CI's stubbed eval on a copy of the tree.
- Skills in `.claude/skills/` hold the detail for their area (themes, binds, hosts, packages, secrets, mail, Bokio, the installer, EXWM/i3); read the matching one before working there. Agents: `nix-eval-debugger` (a failing eval) and `module-auditor` (read-only review).
- `homeManager.claudeCode` (`programs/claude/claude-code.nix`, added by every profile) installs claude-code through HM with the `mcp-nixos` MCP server and nixd as the `.nix` LSP, both in HM's `--plugin-dir` wrapper, which `claudeLaunchers` (`programs/claude/launchers.nix`) use. It leaves `settings` unset, so `~/.claude/settings.json` stays writable.

## Nix architecture

- `flake.nix` is maintained by hand (flake-file is not used). den is wired in with `inputs.den.flakeModule` in `nix/modules/nix/flake/dendritic-tools.nix`, which also sets the perSystem `pkgs`.
- Home Manager comes from the profile; user config goes in `home-manager.users.${config.systemConstants.userName}`, shared HM modules via `home-manager.sharedModules`. `checks.den-aspects` (`hosts/topology.nix`) catches a den host whose aspect name matches no host file.
- Each host's `hosts/<h>/_hardware.nix` is a plain NixOS module (the `_` keeps import-tree away) that the host file imports explicitly, the same shape `install-host` generates.

**Layers** (`profiles/`):
- `commonConfig` (`common-config.nix`): base system for every host: nix daemon settings (`nixDaemon`, `nix/modules/nix/daemon.nix`), `nixos.nh` (system-wide `nh clean`), sops, systemd-boot, journald, TLP on laptops, the opt-in `commonConfig.suspendThenHibernate` (nomad) and `commonConfig.stayAwakeOnAc` (nomad, xps), and key-only OpenSSH (`AllowUsers erik`; password login `mkDefault false`, xps turns it on; port 22 closed on laptops). `erik` is a nix trusted user except on servers.
- `memory` (`services/memory.nix`): zram, its sysctls and earlyoom, for desktops and servers. earlyoom, not systemd-oomd: sway shares a session scope with its apps, so oomd would kill the whole desktop. The `memory.earlyoomAvoid` list (regexes over the 15-char `comm`; wrapped binaries show as `.<name>-wrapped`) is appended by the module that owns each process.
- `commonDesktop` (`common-desktop.nix`): imports `commonConfig`, `memory`, `devTools` and `pulseaudio`; X server/xkb (LightDM on X stacks, `programs/lightdm.nix` themes it), printing, Thunar, portals, flatpak, fwupd. HM `sharedModules`: `desktopHome` (firefox, vnc, poweralertd), nmtui, desktopApps, fileSearch (mod+Shift+d), vpn.
- `shellHome` (`shell-home.nix`): the shell layer that needs neither NixOS nor a desktop: systemConstants, theme, bash, starship, git; sets `_module.args.isLaptop`. The standalone `homeConfigurations.vps` (`hosts/vps/vps.nix`, with `claudeCode` and `generic.nixpkgsOverlays`; `checks.home-vps` evaluates it) uses it alone.
- `commonHome` (`common-home.nix`): erik's HM base on NixOS hosts, headless-safe: `shellHome` plus stylix, emacs, nh (which also carries `rebuild`, `home-deploy`, `flake-update` and `updates`) and ssh.
- **Profiles** (`profiles.nix`): `mkProfile` owns everything per-user: the home-manager NixOS module and its settings, the user account and its authorized key (the name is `systemConstants.userName`, default `erik`; never write the name literally, use `home-manager.users.${config.systemConstants.userName}`), `generic.nixpkgsOverlays` (`nix/modules/nix/overlays.nix`, the one overlay list; generic so the standalone vps home uses it too), claude-code, `commonHome`, `systemConstants.system.type`, and forwarding `systemConstants.system` to HM. `laptopBaseProfile`/`desktopBaseProfile` (commonDesktop + bluetooth, no WM: the host adds one stack; `commonDesktop` asserts there's a session), `vmProfile` (xfceStack + qemu guest agents), `serverProfile` (commonConfig + memory). Every host uses one; don't also import `inputs.home-manager.nixosModules.home-manager` in a host.
- **Stacks** (`stacks/*-stack.nix`) only list imports (and the `earlyoomAvoid` names of their session processes): a WM's NixOS side, plus its HM half through `home-manager.sharedModules`, so hosts import only the NixOS stack. A host gets one stack (`uiHelpers` and `swayBindings` set `_module.args`). No host uses i3Stack; `installer-i3Stack` keeps it evaluating. swayfx asserts against the proprietary NVIDIA driver, so a nixos-hardware `-nvidia` module needs an X11 stack unless the host passes `--unsupported-gpu` (xps does). Shared session pieces: `waylandBase` (`programs/swayfx/wayland-base.nix`: Wayland packages, grim screenshots, emacs-pgtk, the Emacs daemon) and `x11Base` (`programs/x11-base.nix`: polkit agent, blueman, maim screenshots, xclip, brightnessctl), plus `xSession` (`programs/x-session.nix`: `.xprofile`, X DPI) for the X stacks.
- **EXWM and i3:** see the `exwm-i3` skill. Under EXWM, Emacs is the session: `kill-emacs` (logout) drops back to the LightDM greeter.

**Module arguments injected via `_module.args`** (don't look for them in nixpkgs):
- `pkgsUnstable`: nixpkgs-unstable, instantiated once per system (`generic.pkgsUnstable`, `nix/modules/nix/pkgs-unstable.nix`), available wherever `systemConstants` is imported.
- `isLaptop`: from `shellHome`.
- From `homeManager.uiHelpers` (`programs/ui-helpers/`): `mkWmColors`, `hexToRgba`, `wmWindowRules` (one rule list with per-WM criteria), `mkWmModes` (modal binds + key notification) and `mkPolkitAgent`.
- `swayBindingsData`: from `homeManager.swayBindings` (`programs/wm-bindings/bindings-data.nix`), the **single source of truth** for keybindings. sway (`programs/swayfx/keybindings.nix`, `modes.nix`, the `sway-help` cheatsheet in `help-osd.nix`), i3 and EXWM all derive from it; a bind missing from the data doesn't exist. Details in the `add-bind` skill.
- `mkPolybarScript`: from `homeManager.polybar`.

**Themes** (`theme/`): `selectedTheme` is an enum of the file names in `theme/themes/`; `config.theme` holds the palette and style knobs, and UI modules read it as `let c = config.theme; in …`. `oledTheme = true` gives any theme a black background. stylix (`theme/stylix.nix`) derives a palette from `nix/assets/wallpapers/stylix/` when selected. Reference in the `add-theme` skill; switching is `change-theme`.

**Custom packages:** `nix/packages/<name>/package.nix` is picked up by `lib.packagesFromDirectoryRecursive` (`nix/modules/nix/flake/pkgs-by-name.nix`): as flake `packages.<name>`, and as `pkgs.local.<name>` via `flake.overlays.default`, called with the host's own pkgs (so host overlays reach them). Helper files sit next to `package.nix` (curseforge's `electron-deb.nix`). Packages from an unversioned "latest" URL (curseforge) keep `version`/`url`/`hash`/`etag` in a sibling `source.json`; `nix run .#update-debs` refreshes them and `.github/workflows/update-debs.yml` runs it daily and opens a PR. On a hash mismatch, run it or merge that PR. Chromium's extensions are pinned in `chromium-extensions/extensions.json` (ungoogled-chromium ignores update URLs); `nix run .#update-extensions` refreshes them, in the same workflow and PR.

**CI:** `eval.yml` runs `nix flake check --no-build` on pushes to `main` and PRs, plus `nix build .#install-host` and the lint checks in `nix/modules/nix/flake/lint.nix` (`deadnix`, `shellcheck`, `scripts`, `mail-move`; no nixfmt check because the keybinding tables are hand-aligned). CI has no git-crypt key: `.github/ci/stub-secrets.sh` swaps each encrypted `nix/secrets/<name>.nix` for `.github/ci/<name>-stub.nix` and fails on a plaintext or stub-less secrets file; a module that names a new host needs that key in the hosts stub too. The list of unencrypted files there is in `.github/ci/secrets-lib.sh` (shared with `/check ci` and the pre-commit hook). `build.yml` builds wisp's toplevel and every flake package weekly. `installer/checks.nix` adds eval-only `installer-<stack>`, `installer-all-extras` and `installer-names` systems, so combinations no host uses (EXWM, i3) still evaluate; build them only with `--no-build`. Actions are pinned to commit SHAs; dependabot groups their updates monthly.

## Installing a host

`nix build .#iso`, boot it, run `install-host` (a Python + urwid TUI in `nix/packages/install-host/`, wired in by `installer/`). Details are in the `install-host` skill; for a hand-made host without the ISO see `add-host`.

## Gotchas

- **Audio is PulseAudio** (`programs/audio/pulseaudio.nix`, imported by `commonDesktop`, which sets `services.pipewire.enable = false`; `bluetooth` only adds `extraConfig`). So `xdg-desktop-portal-wlr` is gated on PipeWire in `programs/swayfx/swayfx.nix` (without it, it crash-loops and waybar hangs), and Wayland screen sharing doesn't work. `homeManager.audio` gives `pulsemixer` and `audio-device output|input` (mod+o a / mod+o m).
- **Sway hosts log in with greetd + tuigreet** (`programs/greetd.nix`, imported by `swayfxStack`; it turns LightDM off), X stacks keep LightDM. greetd sources `~/.profile`, so the `exec sway` on tty1 in `bash.profileExtra` runs there too. Changing the display manager kills the running session during `switch`: use `rebuild boot` and reboot.
- **The sway on PATH is Home Manager's wrapper**, so sway flags and session env go in HM's `wayland.windowManager.sway.extraOptions`/`extraSessionCommands`, not `programs.sway.*`; `homeManager.swayfx` passes them into `pkgs.swayfx.override`.
- **Sway session services bind to `sway-session.target`**, not `graphical-session.target`: NixOS starts `nixos-fake-graphical-session.target` for sway and never stops it, so those would start before `WAYLAND_DISPLAY` exists and outlive the session. Don't override HM's default sway `extraCommands`, which start and stop the target.
- Hardware: `nixos.intelGen9Graphics` (`hardware/intel-gen9-graphics.nix`, nomad and xps) also defines the matching Firefox decode prefs (`homeManager.intelVideoDecode`); `homeManager.dellU2722d` is the desk monitor layout. nomad runs `throttled` with thermald off on purpose, because the two fight over the CPU power limits. Gaming is summarised in `programs/gaming/gaming.nix`'s header.
- Firefox's search engines, prefs and extensions are in `programs/browsers/firefox/profile.nix`.
- `homeManager.nh` points `programs.nh.flake` at `~/dotfiles`, so a bare `nh os switch` uses the working tree.
- To override a value nixpkgs sets at normal priority (e.g. `xdg.portal.wlr.enable` from the sway module), use `lib.mkForce`; a plain assignment errors with conflicting definitions.

## Assets and tools

- `nix/assets/`: files modules ship: `emacs.d/` (see `programs/emacs/emacs.nix`'s header), `exwm/`, `mail/mail-move.sh`, `wallpapers/` (`default.jpg` is the default `systemConstants.wallpaper`; `stylix/` is the stylix source).
- `nix/tools/`: repo tooling modules don't ship: `nixfmt-if-clean.sh` (the `nix fmt` formatter and the post-edit hook) `check-doc-links.sh` (the `docs-links` check: relative links in the markdown must resolve) and `tests/` (`test-mail-move.sh`, the `mail-move` check).

## Mail

nomad reads Proton mail in Emacs through `homeManager.mail` (`programs/mail/*.nix`; the sync pipeline is `sync.nix`); the pipeline, write-back rollout (`mailSync.stage`) and one-time setup are in the `mail` skill. Rules that always hold: nothing may run mbsync outside the `mail-sync` pipeline (there is no `services.mbsync`); `mail-move` never touches Drafts or `Labels/`; `mailSync.stage` is raised by hand only, after checking the previous stage against the web app; use `127.0.0.1`, never `localhost`; the bridge password lives in gnome-keyring, not sops.
