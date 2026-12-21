# dotfiles

[![eval](https://github.com/erik-sundin-git/dotfiles/actions/workflows/eval.yml/badge.svg)](https://github.com/erik-sundin-git/dotfiles/actions/workflows/eval.yml)

My NixOS machines, described by one Nix flake.

- **One flake, several hosts.** Every machine is a `nixosConfigurations.<host>` output of [`flake.nix`](flake.nix).
- **Home Manager inside NixOS.** User config (shell, editor, desktop) is built and switched together with the system, not as a separate `home-manager switch`.
- **SwayFX desktop.** The laptops run SwayFX (sway with blur and rounded corners) with waybar, foot and fuzzel. EXWM, i3 and XFCE also exist as stacks; they all share one keybinding table and one theme system.
- **Dendritic layout.** There is no import list. Every `.nix` file under `nix/modules/` is a flake-parts module that defines *named* modules (`flake.modules.nixos.<name>`, `flake.modules.homeManager.<name>`), and hosts import those by name. Adding a feature means adding a file.

## Hosts

| Host       | Kind              | Desktop |
|------------|-------------------|---------|
| `nomad`    | ThinkPad laptop   | SwayFX  |
| `specter`  | Laptop            | SwayFX  |
| `xps`      | Dell XPS laptop   | SwayFX  |
| `ether`    | Virtual machine   | XFCE    |
| `wisp`     | Headless server   | none    |
| `live-iso` | Installer ISO     | sway, running the `install-host` installer |

More in [docs/hosts-and-installing.md](docs/hosts-and-installing.md).

## Quick start

```bash
git clone https://github.com/erik-sundin-git/dotfiles ~/dotfiles
cd ~/dotfiles
```

**Private data is encrypted.** The repo is public, so LAN host names and addresses, mail aliases and similar live in `nix/secrets/`, encrypted with git-crypt (and runtime secrets with sops-nix). Modules import those files, so a plain clone can't evaluate until it's unlocked:

```bash
git-crypt unlock ~/.config/git-crypt/dotfiles.key
```

Without the key (a visitor, or CI), swap each encrypted file for its harmless stub in `.github/ci/<name>-stub.nix`. That is what CI does, and what this script reproduces locally:

```bash
.github/ci/ci-check.sh    # copy the tree, swap in the stubs, nix flake check --no-build
```

**Not the owner?** A plain clone fails to evaluate with a `GITCRYPT` parse error, because those files need the key. [docs/forking.md](docs/forking.md) explains what works without it and how to fork the repo and run it on your own machines.

**Switch a host** (on that host):

```bash
rebuild                   # nh os switch ~/dotfiles#<this host>
rebuild boot              # for changes that would kill the running session
rebuild remote            # build on a remote builder, activate locally
updates                   # which installed packages a flake update would change
nix flake check --no-build   # evaluate every host without building
```

**Install a new machine** from the live ISO:

```bash
nix build .#iso           # boot it, then run install-host
```

See [docs/operations.md](docs/operations.md) for updates, checks, CI and secrets, and [docs/hosts-and-installing.md](docs/hosts-and-installing.md) for installing.

## Forking

Every step below was tested on a fresh fork. Each one says which file to edit; [docs/forking.md](docs/forking.md) explains why.

**1. Fork and clone.** Fork on GitHub, then clone your fork to `~/dotfiles`. The encrypted files in `nix/secrets/` are the owner's and can't be read; the next step replaces them.

**2. Create your own secrets.**

```bash
git-crypt init                                         # a new key, only for your fork
git-crypt export-key ~/.config/git-crypt/dotfiles.key  # back it up somewhere safe
cp .github/ci/hosts-stub.nix nix/secrets/hosts.nix     # templates with made-up values
cp .github/ci/mail-stub.nix  nix/secrets/mail.nix
```

Edit `nix/secrets/hosts.nix` to list your machines, e.g. `{ mylaptop = { ip = "192.168.1.20"; }; }`; each becomes an `ssh mylaptop` alias. Then `git add nix/secrets` and check that `git-crypt status nix/secrets` shows both files as `encrypted`.

**3. Remove the owner's access.** Skipping this lets the owner log in to your machines.

- `nix/modules/profiles/profiles.nix`: replace the `ssh-ed25519 ...` key with yours (`cat ~/.ssh/id_ed25519.pub`).
- `nix/modules/nix/daemon.nix`: delete the `"vps-1:..."` line, the owner's build server key.
- `nix/modules/nix/nh/rebuild.nix`: set the `rebuild.buildHost` default to `null`.

**4. Set your identity** in `nix/modules/system-constants/system-constants.nix`: `userName` (your login name), `adminName` and `adminEmail` (your git author). The time zone and locale are in `nix/modules/profiles/common-config.nix`, the keyboard layout under `keyboard` in the same constants file.

**5. Remove the owner's hosts.**

```bash
git rm -r nix/modules/hosts/{nomad,specter,xps,ether,wisp}   # keep live-iso: it is the installer ISO
```

In `nix/modules/hosts/topology.nix`, delete the `den.hosts.x86_64-linux.<host> = { };` lines (keep the `install-host inserts new hosts` comment). In `.github/workflows/build.yml`, swap `wisp` for one of your hosts once you have one.

**6. Point the installer at your fork:** `REPO_URL` in `nix/packages/install-host/install_host/repo.py`.

**7. Check, commit and push.**

```bash
git add -A && nix flake check --no-build   # should end with "all checks passed!"
git commit -m "Make it mine" && git push
```

**8. Install your first machine.**

```bash
nix build .#iso                              # then write result/iso/*.iso to a USB stick
```

Copy `dotfiles.key` to a second USB stick, boot the ISO on the target machine and run `install-host`. It clones your fork, unlocks it with your key, asks for the host name, profile, desktop and disk, and writes the new host into the repo. After the reboot, log in, commit and push the new host files from `~/dotfiles`, and use `rebuild` from then on.

## Repo map

```
flake.nix, flake.lock     inputs; outputs = import-tree ./nix/modules
nix/
  modules/                every .nix file here is auto-imported
    hosts/                one folder per host, plus topology.nix
    profiles/             shared layers (base system, desktop, home) and profiles
    stacks/               one per window manager (swayfx, exwm, i3, xfce)
    programs/             user programs and session daemons
    services/             system services (zram and earlyoom, bluetooth, libvirt)
    hardware/             shared hardware modules (Intel GPU, monitor layout)
    shell/                bash, starship, ssh and vnc
    theme/                the theme system, one file per palette, stylix
    system-constants/     shared settings: user name, host type, keyboard, LAN hosts
    installer/            what install-host offers, and its eval checks
    nix/                  Nix daemon settings, flake-parts setup, lint checks
  assets/                 non-Nix files modules ship (Emacs config, wallpapers, scripts)
  packages/               custom packages, one folder each (package.nix)
  secrets/                git-crypt and sops encrypted data
  tools/                  repo tooling (formatter wrapper, tests, link check)
.github/                  CI workflows and the secrets stubs
.githooks/                pre-commit and pre-push hooks
.claude/                  Claude Code settings, hooks, skills and agents
docs/                     human documentation (this README's companions)
```

The full folder map and how the pieces fit together is in [docs/architecture.md](docs/architecture.md).

## Documentation

Start at [docs/README.md](docs/README.md), the index. The guides:

- [Architecture](docs/architecture.md): flake structure, the layers from base system to host, the folder map, injected module arguments, custom packages.
- [Hosts and installing](docs/hosts-and-installing.md): the machines, the ISO installer, adding a host.
- [Desktop](docs/desktop.md): window manager stacks, bar, keybindings, themes, apps.
- [Operations](docs/operations.md): rebuilding, updates, checks, CI, secrets, troubleshooting.
- [Using it without the key](docs/forking.md): evaluating with the stubs, borrowing modules, forking it for your own machines.

[AGENTS.md](AGENTS.md), [CLAUDE.md](CLAUDE.md) and the skills in [.claude/skills/](.claude/skills/) are the guidance for coding agents (Codex, Claude Code). They are denser and more rule-shaped than `docs/`, but they are accurate and worth reading when you change something.

