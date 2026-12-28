# Repository Guidelines

Shared, tool-neutral guidance for coding agents (Codex, Claude Code). `CLAUDE.md` imports this file and adds Claude-specific detail.

## What this repo is

Personal dotfiles for Erik Sundin: a single Nix flake producing NixOS configurations (Home Manager embedded as a NixOS module) for several hosts. Everything lives under `nix/`; the repo root holds only `flake.nix`/`flake.lock` and tool files. Non-Nix files that modules ship go in `nix/assets/`, which is outside `nix/modules/`, so import-tree never tries to import them; repo tooling that modules don't ship (the formatter, shell tests) goes in `nix/tools/`. Packages are in `nix/packages/`, private or encrypted data in `nix/secrets/`, installer tests in `nix/packages/install-host/tests/`.

**Path convention:** a bare path (`hosts/topology.nix`, `programs/swayfx/`) is relative to `nix/modules/`. Repo-root paths start with `nix/assets`, `nix/tools`, `nix/packages`, `nix/secrets`, `.github`, `.claude`. The directory `nix/modules/nix/` is always written in full.

## Hosts

| Host | Kind | Desktop | Notes |
|------|------|---------|-------|
| `nomad` | ThinkPad T480s laptop | swayfxStack (`laptopBaseProfile`) | + gaming, virtManager, mail; NAT forward to a libvirt VM; theme `stylix` |
| `specter` | Laptop | swayfxStack | |
| `xps` | Dell XPS 15 7590 | swayfxStack | + gaming, music (HX Edit, lento); theme `stylix` (planets.png), with a true-black bar on the OLED panel (`waybarOledOutputs`); split over `hosts/xps/` (`nvidia.nix`, `power.nix`). GTX 1650 via PRIME offload (`nvidia-offload <cmd>`; Steam games need the launch option `game %command%`, which adds gamemode, or they run on the iGPU), NVIDIA `nvidiaPackages.latest` (620) on gaming's `linuxPackages_latest`, sway runs with `--unsupported-gpu` |
| `ether` | VM | xfceStack | GRUB on `/dev/vda` (`commonConfig.bootEFI = false`) |
| `wisp` | Headless server | none | `serverProfile` (`commonConfig`, not `commonDesktop`); lid/suspend disabled |
| `live-iso` | ISO | sway (no DM) | Plain `nixosSystem`, not a den host; built with `nix build .#iso`. Installer session (`install-host`) |

**`vps`** (Contabo, Debian 13), reached with `ssh vps` (as erik), is **not** a NixOS host: its system is outside the flake, so check its state on the VPS itself. Only erik's home there is managed, as the standalone Home Manager config `homeConfigurations.vps` (`hosts/vps/vps.nix`: `shellHome` + `claudeCode` + `targets.genericLinux`), evaluated on a NixOS host and deployed with `home-deploy vps`; the VPS has no checkout and no git-crypt key. It is the build host for `rebuild remote`: a multi-user Nix install, an unprivileged `nixbuilder` user (not a nix trusted user; `ssh vps-builder`, key `~/.ssh/vps-builder`), builds signed with `vps-1` (secret key `/etc/nix/vps-1.sec`; the public key is trusted in `nix/modules/nix/daemon.nix`) and the nix-daemon capped by `nixbuild.slice`. The GTNH Minecraft server that used to run there is disabled (`gtnh.service`); its data is still in `/var/lib/gtnh`.

Each host sets `systemConstants.system = { host; type; }` (`type` is laptop/desktop/server; `host` is a free string). Every host imports a profile, which sets `type` and forwards the HM copy, so a host sets only `host` (and its own `system.stateVersion`). Downstream modules branch on it (e.g. `isLaptop`, the per-host `rebuild` script, TLP only on laptops).

## Commands

```bash
rebuild [switch|boot|test|build] [nh args]   # script: nh os <action> ~/dotfiles#<host>, default switch; warns when main is behind origin
rebuild remote [action] [nh args]         # same, built on the VPS (nh --build-host vps-builder --use-substitutes), activated locally; rebuild.buildHost, null on servers
home-deploy vps                           # evaluate homeConfigurations.vps here, build and activate it on the VPS (existing dotfiles kept as *.backup)
updates                                   # which installed packages would change if every input were updated (evaluates only; flake.lock untouched)
nh os switch ~/dotfiles#nomad             # same, explicit
nix flake check --no-build                # evaluate every host: fastest regression check after refactors
nix build .#nixosConfigurations.wisp.config.system.build.toplevel    # build without switching
nix eval .#nixosConfigurations.nomad.config.<option.path>            # inspect one resolved option
nix build .#iso                           # live installer ISO
nix build .#install-host                  # installer, runs its pytest suite
nix run .#install-host -- --dry-run       # installer flow without installing
nix fmt [files]                           # nixfmt, but only files whose committed version is already nixfmt-clean (or new): hand-aligned tables stay
nix develop                               # nixfmt, deadnix, shellcheck, nixd, sops, ssh-to-age, git-crypt, python3 + urwid/pytest
nix build .#checks.x86_64-linux.{deadnix,shellcheck,scripts,mail-move,docs-links}   # the lint checks CI builds
```

Git hooks live in `.githooks/` (Home Manager sets `core.hooksPath` for `~/dotfiles`; git also pulls with rebase). `pre-commit` refuses a plaintext `nix/secrets` file or a new secrets file without its CI stub; `pre-push` refuses untracked `.nix` files under `nix/` and builds deadnix (`SKIP_DOTFILES_PREPUSH=1` skips it). New shell scripts under `nix/assets`, `nix/tools`, `.claude`, `.githooks` or `.github/ci` are shellchecked, so give them a shebang or a `# shellcheck shell=bash` line.

Evaluation (`nix flake check --no-build`) is the check; CI runs it plus `nix build .#install-host`. The only unit tests are the installer's (pytest: spec, nixgen, system, repo/rollback/revalidate against a scratch git repo).

## Nix layout (dendritic)

`flake.nix` is a one-liner: `flake-parts.lib.mkFlake ... (import-tree ./nix/modules)`. Every `.nix` file under `nix/modules/` is auto-imported as a flake-parts module. There is no import list: **a new file is live as soon as it is `git add`ed** (Nix flakes only see git-tracked files and fail with "undefined variable" otherwise, so `git add` every new file immediately). import-tree skips only paths containing `/_` and non-`.nix` files.

- Top-level folders under `nix/modules/`: `profiles/` (the shared layers and profiles), `stacks/` (one per window manager), `hosts/`, `programs/` (user programs and session daemons), `services/` (system services), `hardware/`, `shell/`, `theme/`, `system-constants/`, `installer/`, and `nix/` (Nix tooling and the flake-parts setup in `nix/flake/`). A module that is one file is a flat `<name>.nix`; a folder only when it has several files.
- Files define named modules, never plain ones: `flake.modules.nixos.<name>`, `flake.modules.homeManager.<name>`, `flake.modules.generic.<name>` (both layers). One file may define several types under the same name, and several files may contribute to one name; they merge.
- Consumers import by name: `imports = with inputs.self.modules.nixos; [ commonDesktop swayfxStack ];`.
- Hosts are wired with `den`: `hosts/topology.nix` registers `den.hosts.x86_64-linux.<host>`; each host file defines `den.aspects.<host>.nixos` and imports its `./_hardware.nix`. The names must match exactly (a mismatch silently applies nothing and fails with "boot loader not configured"). Each host file sets `system.stateVersion` itself; never change it for an existing host.
- Host files wire modules together rather than duplicating shared settings; host-specific values stay in the host module.
- Style: two-space indentation, attribute sets for related options, lower-camel-case module names; follow nearby code.

## Conventions

- The user bumps `flake.lock` themselves. Never run `nix flake update` or bump existing inputs; locking a newly added input is fine.
- Keep `with pkgs;` in Nix modules; don't rewrite it to `pkgs.X`.
- Emacs config (`programs/emacs/emacs.nix`, `nix/assets/emacs.d`, emacs-overlay) is out of scope for broad cleanups unless asked.
- Settled decisions (don't re-propose without a new reason): `erik` stays a nix trusted user ("keep for now"); wine and winetricks stay in `gaming`; no LUKS; no PipeWire (audio is PulseAudio on purpose); gammastep keeps fixed 07:00/21:00 times, not lat/long; Swedish `LC_*` formats stay with English system language. forge, Hyprland and LibreWolf were removed; i3 stays as a stack synced to the sway binds. Battle.net via umu is intended even though gaming config is otherwise Steam-only (skip lutris/heroic/bottles).
- Don't run `nix flake check` or builds in the middle of a task; the user (or `/check`) does the final check.
- Commits: short imperative subjects prefixed by the area (`mail: fix inbox tagging`), focused. Never add `Co-Authored-By` trailers. PRs explain the user-visible change, the evaluation/build commands run, and host-specific impact.

## Secrets

The repo is public, so private data goes in `nix/secrets/`. Never commit plaintext credentials, tokens or private keys, and never hardcode a LAN IP in a module (use `systemConstants.network.hosts`; every entry is also an ssh host, so `ssh <host>` reaches it).

- git-crypt (`hosts.nix`, `mail.nix`, every file in the directory except `.gitattributes`, `.sops.yaml`, `secrets.yaml`) is for data that may end up in the world-readable nix store. The repo must be unlocked (`git-crypt unlock ~/.config/git-crypt/dotfiles.key`) or eval fails. After adding a file, confirm with `git-crypt status nix/secrets`.
- Runtime secrets (passwords, tokens) go in `nix/secrets/secrets.yaml` via sops-nix; the values never enter the store. Run `sops` from `nix/secrets/`.
- CI has no git-crypt key: each encrypted `nix/secrets/<name>.nix` needs a stub `.github/ci/<name>-stub.nix`. See the `add-secret` skill.
