# Architecture

How the flake is put together: where a setting lives, how a host is assembled from named modules, and why it is laid out this way. For the machines themselves see [hosts-and-installing.md](hosts-and-installing.md); for the window manager stacks and theming in use see [desktop.md](desktop.md); for day-to-day commands, CI and secrets see [operations.md](operations.md). Agent-level detail (gotchas, the exact rules coding agents follow) is in [AGENTS.md](../AGENTS.md) and [CLAUDE.md](../CLAUDE.md).

## The short version

- Every `.nix` file under `nix/modules/` is a flake-parts module, imported automatically. There is no import list.
- Files don't configure a system directly. They define **named modules** (`flake.modules.nixos.gaming`, `flake.modules.homeManager.waybar`, ...) that other modules pull in by name.
- A host is a short file that picks a **profile**, one **window manager stack** and a few extras. Everything else comes from those.
- Home Manager runs inside NixOS, so one `nixos-rebuild` (via `nh`) builds the system and the user's home together.

## The dendritic pattern

[`flake.nix`](../flake.nix) is essentially one line of outputs:

```nix
outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./nix/modules);
```

[import-tree](https://github.com/vic/import-tree) walks `nix/modules/` and hands every `.nix` file to [flake-parts](https://flake.parts) as a module. This is the "dendritic" style: the file tree is the module list, and each file is a self-contained feature rather than a fragment of one big host config.

Two rules follow from that:

1. **New files must be `git add`ed.** A flake only sees files tracked by git, so an untracked module simply doesn't exist, usually surfacing as "undefined variable" or a missing attribute.
2. **Paths containing `/_` are skipped.** That is how files that are not flake-parts modules can live in the tree. Each host's `_hardware.nix` is a plain NixOS module that the host file imports by relative path.

The flake-parts setup itself (the `modules` flake module, den, the single `x86_64-linux` system, unfree-enabled `pkgs` for packages and checks) is in [`nix/modules/nix/flake/dendritic-tools.nix`](../nix/modules/nix/flake/dendritic-tools.nix).

### Named modules

A file contributes to one or more named modules in three classes:

| Class | Option | Used by |
|-------|--------|---------|
| NixOS | `flake.modules.nixos.<name>` | system configuration |
| Home Manager | `flake.modules.homeManager.<name>` | erik's user configuration |
| Generic | `flake.modules.generic.<name>` | both: no class tag, so NixOS and HM accept it |

Consumers import by name, never by path:

```nix
imports = with inputs.self.modules.nixos; [ laptopBaseProfile swayfxStack gaming ];
```

Several files may define the same name; the module system merges them. That is what lets a feature be split over a folder without an index file. For example, `homeManager.uiHelpers` is four files in [`programs/ui-helpers/`](../nix/modules/programs/ui-helpers/), and each theme in [`theme/themes/`](../nix/modules/theme/themes/) adds its palette to `generic.theme`. One file can also define a NixOS and a Home Manager module under the same name, as the stacks do.

Why bother: modules stop depending on where they sit in the tree, moving a file never breaks an import, and any host can use any feature by naming it.

## Hosts with den

Hosts are wired with [den](https://github.com/denful/den), which turns host declarations into `nixosConfigurations`:

- [`hosts/topology.nix`](../nix/modules/hosts/topology.nix) registers each host: `den.hosts.x86_64-linux.<host> = { };`.
- Each host file defines the matching aspect, `den.aspects.<host>.nixos`, holding an ordinary NixOS module. A host may be spread over several files that all contribute to the same aspect; [`hosts/xps/`](../nix/modules/hosts/xps/) splits out `nvidia.nix` and `power.nix` this way.
- The host module imports its profile, its stack, any extras, and `./_hardware.nix`, then sets `systemConstants.system.host` and `system.stateVersion`.

The names must match exactly. A registered host with no matching aspect evaluates as an empty system and fails late with "boot loader not configured", so `topology.nix` also defines a `den-aspects` check that names such hosts.

`system.stateVersion` sits in each host file on purpose: it records the release the host was installed with and must never change for an existing machine.

The live installer ISO ([`hosts/live-iso/`](../nix/modules/hosts/live-iso/)) is the exception: a plain `nixosSystem`, not a den host.

## Layers

A desktop host is built from a few layers, each with a clear scope. They live in [`nix/modules/profiles/`](../nix/modules/profiles/).

| Module | Class | Scope |
|--------|-------|-------|
| `commonConfig` | NixOS | Every host, servers included: networking, locale, boot loader, OpenSSH, nix daemon settings, `nh`, sops. Opt-in power options (`suspendThenHibernate`, `stayAwakeOnAc`). |
| `commonDesktop` | NixOS | Hosts with a screen: imports `commonConfig`, `memory`, `devTools` and `pulseaudio`; X server and keyboard, printing, Thunar, portals, firmware. Adds the HM modules `desktopHome`, `nmtui`, `desktopApps` and `vpn`. Asserts that a WM session exists. |
| `shellHome` | HM | The shell layer that needs neither NixOS nor a desktop: `systemConstants`, `theme`, bash, starship, git. `commonHome` builds on it; the standalone `vps` home uses it alone. |
| `commonHome` | HM | erik's home on every NixOS host: `shellHome` plus Emacs, ssh, nh, stylix. Only things that work headless. |
| `desktopHome` | HM | The graphical part of the home: Firefox, VNC, `poweralertd` on laptops. |
| `diskLayout` | NixOS | The disko partition layout that `install-host` creates. |

The split between `commonHome` and `desktopHome` exists so that the headless server gets a usable shell environment without pulling in a browser.

### Profiles

[`profiles.nix`](../nix/modules/profiles/profiles.nix) defines `mkProfile`, which owns everything about the user and Home Manager in one place:

- the Home Manager NixOS module (`useGlobalPkgs`, `useUserPackages`, the HM user),
- the user account (named by `systemConstants.userName`) and its authorized SSH key,
- the shared overlay list (`nixpkgsOverlays`),
- the HM modules every host gets (`commonHome`, `claudeCode`),
- `systemConstants.system.type`, and forwarding `systemConstants.system` and `userName` into Home Manager so both sides agree.

On top of it are four profiles. Every host imports exactly one:

| Profile | Type | Includes |
|---------|------|----------|
| `laptopBaseProfile` | laptop | `commonDesktop`, `bluetooth`; no window manager |
| `desktopBaseProfile` | desktop | same as laptop |
| `vmProfile` | desktop | `commonDesktop`, `xfceStack`, qemu and spice guest agents |
| `serverProfile` | server | `commonConfig`, `memory`; lid and sleep disabled |

The laptop and desktop profiles deliberately leave out the window manager, so the host picks one stack. Because the profile already brings Home Manager, a host must not import `inputs.home-manager.nixosModules.home-manager` again.

### Stacks

A stack ([`nix/modules/stacks/`](../nix/modules/stacks/)) bundles everything one window manager session needs, on both sides: `swayfxStack`, `i3Stack`, `exwmStack` and `xfceStack`. Each file defines:

- a NixOS module (`flake.modules.nixos.<name>Stack`): display manager, the WM's system side, earlyoom exceptions for the session's processes;
- an HM module of the same name: the WM config, bar, launcher, terminal, lock screen, notifications;
- an installer entry (`flake.installer.stacks.<name>`) so `install-host` can offer it.

The NixOS half adds the HM half itself:

```nix
home-manager.sharedModules = [ inputs.self.modules.homeManager.swayfxStack ];
```

So a host imports only the NixOS stack and gets both. The same trick is used by other features that span both layers (`gaming`, `pulseaudio`, `zathura`, `intelGen9Graphics`): the host asks for one NixOS module and the user side follows. Choose one stack per host; some helpers they share set module arguments and cannot be imported twice. What each stack contains is covered in [desktop.md](desktop.md).

### How a host is composed

Taking nomad as the example:

```mermaid
flowchart TD
  host["hosts/nomad/nomad.nix<br/>den.aspects.nomad.nixos"]
  hw["./_hardware.nix"]
  profile["laptopBaseProfile<br/>(mkProfile: HM, erik, overlays)"]
  stack["swayfxStack (NixOS)"]
  extras["gaming, virtManager,<br/>intelGen9Graphics, zathura"]
  cd["commonDesktop"]
  cc["commonConfig"]
  mem["memory, devTools,<br/>pulseaudio, bluetooth"]
  ch["commonHome (HM)"]
  dh["desktopHome, nmtui,<br/>desktopApps, vpn (HM)"]
  sh["swayfxStack (HM)<br/>swayfx, waybar, foot, fuzzel..."]
  hmuser["home-manager.users.&lt;user&gt;<br/>(host's own HM extras, theme)"]

  host --> hw
  host --> profile
  host --> stack
  host --> extras
  host --> hmuser
  profile --> cd
  profile --> ch
  cd --> cc
  cd --> mem
  cd -. sharedModules .-> dh
  stack -. sharedModules .-> sh
```

Solid arrows are `imports`; dotted ones are HM modules added through `home-manager.sharedModules`.

Host-specific Home Manager settings go in the host file under `home-manager.users.${config.systemConstants.userName}` (nomad picks its theme and adds `mail`, `gh` and a monitor layout there).

## Folder map

### `nix/`

| Path | What |
|------|------|
| [`nix/modules/`](../nix/modules/) | Every flake-parts module; auto-imported. |
| [`nix/assets/`](../nix/assets/) | Non-Nix files modules reference: the Emacs config (`emacs.d/`), EXWM elisp, wallpapers, the mail mover script. Outside `modules/` so import-tree never sees them. |
| [`nix/packages/`](../nix/packages/) | Custom packages, one directory each (see below). |
| [`nix/tools/`](../nix/tools/) | Repo tooling: the conditional nixfmt wrapper, the doc link checker and test scripts. |
| `nix/secrets/` | Private data. `hosts.nix` holds the LAN inventory and is git-crypt encrypted; runtime secrets go in sops. See [operations.md](operations.md). |

### `nix/modules/`

| Folder | Contents |
|--------|----------|
| [`hosts/`](../nix/modules/hosts/) | `topology.nix` and one folder per host (plus `live-iso/`). |
| [`profiles/`](../nix/modules/profiles/) | The layers and profiles described above. |
| [`stacks/`](../nix/modules/stacks/) | One file per window manager stack. |
| [`programs/`](../nix/modules/programs/) | Per-application modules: sway, waybar, Emacs, Firefox, mail, gaming, the shared bind data and UI helpers, and so on. |
| [`services/`](../nix/modules/services/) | System services: `memory` (zram + earlyoom), `bluetooth`, `virtManager`. |
| [`shell/`](../nix/modules/shell/) | bash, starship, ssh (generated from the host inventory), vnc. |
| [`hardware/`](../nix/modules/hardware/) | Reusable hardware bits (Intel gen9 graphics, a monitor layout). |
| [`theme/`](../nix/modules/theme/) | The theme option, stylix, and one file per palette in `themes/`. |
| [`system-constants/`](../nix/modules/system-constants/) | The `systemConstants` options. |
| [`installer/`](../nix/modules/installer/) | The `flake.installer` registry, the `install-host` module and its eval checks. |
| [`nix/`](../nix/modules/nix/) | Nix itself: daemon settings, overlays, `pkgsUnstable`, sops, `nh`/`rebuild`, and the flake plumbing in `flake/` (dendritic setup, packages, lint checks, dev shell). |

## Cross-cutting configuration

### `systemConstants`

[`system-constants.nix`](../nix/modules/system-constants/system-constants.nix) defines `generic.systemConstants`, a set of options that both NixOS and Home Manager read, so a value is stated once:

- `userName`, the one login user (`erik` by default). The account, the HM user, sshd, nix trust and the installer all read it, so renaming the user is one line.
- `system.host` and `system.type` (laptop, desktop or server). Hosts set `host`; the profile sets `type` and forwards both into HM. Modules branch on `type` (TLP and `poweralertd` on laptops only, trusted users off on servers).
- `keyboard.layout` and `keyboard.options` for X and Wayland.
- `wallpaper` and `thermalZonePath` for the bars and lock screens.
- `network.hosts`, the LAN inventory read from the encrypted `nix/secrets/hosts.nix`. `shell/ssh.nix` turns each entry into an ssh host block, and modules that need an address look it up here, so no IP is ever written in a module.

`commonConfig` imports it on the NixOS side and `shellHome` on the HM side.

### Theme

[`theme/theme.nix`](../nix/modules/theme/theme.nix) defines `generic.theme`, imported by `shellHome`. It provides:

- `selectedTheme`, an enum built from the file names in `theme/themes/`, so adding a theme is adding one file;
- `theme`, a submodule holding the palette (21 required colors, checked by an assertion) plus style knobs such as `accent`, `rounding`, `gaps`, `opacity`, `blur` and `fontFamily`;
- `oledTheme`, which forces true black on any theme.

UI modules read `config.theme` and never hard-code a color, so switching theme is one line in the host's HM block. The theme lives on the HM side; the few NixOS modules that need colors (the LightDM greeter) read them from `config.home-manager.users.erik`. Themes, stylix and the OLED variant are described in [desktop.md](desktop.md).

## Module arguments

Some values reach modules as function arguments rather than options, set through `_module.args`. They don't come from nixpkgs, so search the repo for them:

| Argument | Set by | Available in |
|----------|--------|--------------|
| `pkgsUnstable` | [`nix/modules/nix/pkgs-unstable.nix`](../nix/modules/nix/pkgs-unstable.nix), via `generic.systemConstants` | NixOS and HM, wherever `systemConstants` is imported |
| `isLaptop` | `shellHome` | HM |
| `mkWmColors`, `hexToRgba`, `mkWmModes`, `wmWindowRules`, `mkPolkitAgent` | `homeManager.uiHelpers` ([`programs/ui-helpers/`](../nix/modules/programs/ui-helpers/)) | HM, in the WM modules that import it |
| `swayBindingsData` | `homeManager.swayBindings` ([`bindings-data.nix`](../nix/modules/programs/wm-bindings/bindings-data.nix)) | HM: sway, i3 and EXWM |

`pkgsUnstable` is instantiated once per system for the whole flake, not per host, which keeps evaluation fast. `swayBindingsData` is the single source of truth for key bindings: sway's config, its mode popups and cheatsheet, and the i3 and EXWM bindings are all generated from it.

Since `uiHelpers` and `swayBindings` define module arguments, importing either twice into one home is an error. That is one reason a host gets only one stack.

## Custom packages

Each directory in [`nix/packages/`](../nix/packages/) holds a `package.nix` written in `callPackage` style. [`pkgs-by-name.nix`](../nix/modules/nix/flake/pkgs-by-name.nix) feeds the directory to `lib.packagesFromDirectoryRecursive` twice:

- as flake outputs, `packages.<name>`, so `nix build .#<name>` and `nix run .#update-debs` work;
- as an overlay, `flake.overlays.default`, which puts them under `pkgs.local.<name>`.

The overlay is applied by `generic.nixpkgsOverlays` ([`nix/modules/nix/overlays.nix`](../nix/modules/nix/overlays.nix)), the one overlay list every profile, the ISO and the standalone `vps` home share (it also adds NUR). Because the overlay calls the packages with the host's own `pkgs`, host overlays and nixpkgs config reach them and there is no second nixpkgs instance. Adding a package is adding a directory; no registration needed.

Packages downloaded from an unversioned "latest" URL keep their version and hash in a `source.json` next to `package.nix`, which `update-debs` refreshes (see [operations.md](operations.md)).

## The installer registry

Stacks, profiles and themes also describe themselves to the installer through `flake.installer` (options in [`installer/options.nix`](../nix/modules/installer/options.nix)): a stack file registers its label and session type, `profiles.nix` registers the four profiles, and `theme.nix` registers the theme names. `install-host` reads that registry to build its menus, and [`installer/checks.nix`](../nix/modules/installer/checks.nix) evaluates every stack and feature, including combinations no real host uses, so EXWM and i3 keep evaluating. See [hosts-and-installing.md](hosts-and-installing.md).

## Adding things

| To add | Do |
|--------|----|
| A feature | New file under `nix/modules/` defining `flake.modules.<class>.<name>`, `git add` it, import it by name from a host or layer. |
| A host | Register in `topology.nix`, add `hosts/<name>/<name>.nix` with `den.aspects.<name>.nixos` and `_hardware.nix`. Or use the installer. |
| A theme | Add `theme/themes/<name>.nix`. |
| A package | Add `nix/packages/<name>/package.nix`; use it as `pkgs.local.<name>`. |

The repo's skills in [`.claude/skills/`](../.claude/skills/) hold step-by-step versions of these for coding agents, and are readable by people too.
