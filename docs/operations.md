# Operations

How to run this repo day to day: rebuilding hosts, updating inputs, keeping the store small, checking changes, CI, git hooks, secrets and the problems that come up most often.

For how the modules fit together see [architecture.md](architecture.md). Hosts and the installer are in [hosts-and-installing.md](hosts-and-installing.md), and the desktop in [desktop.md](desktop.md).

## Rebuilding a host

Every host gets a `rebuild` script from Home Manager ([rebuild.nix](../nix/modules/nix/nh/rebuild.nix)). It wraps [nh](https://github.com/nix-community/nh) and fills in the flake path (`~/dotfiles`) and the current host's name, so you never type `#nomad` by hand.

```bash
rebuild                  # nh os switch ~/dotfiles#<this host>
rebuild boot             # build, make it the boot default, activate on next boot
rebuild test             # activate now, but don't add a boot entry
rebuild build            # build only
rebuild switch --dry     # anything after the action goes to nh
```

The first word picks the action (`switch` by default). Before running nh it fetches `origin` (giving up after 5 seconds, so offline is fine) and warns when local `main` is behind `origin/main`, which catches rebuilding a laptop from a stale checkout.

`rebuild` is a script, not a shell alias, so it also works in non-interactive shells. Because `programs.nh.flake` points at `~/dotfiles`, a bare `nh os switch` uses the working tree too, and you can always spell it out:

```bash
nh os switch ~/dotfiles#nomad
```

On sway, `mod+Shift+r` ([`rebuild-prompt`](../nix/modules/programs/swayfx/rebuild-prompt.nix)) opens a floating terminal that builds with live progress, then shows the package diff and the sudo prompt. If the build fails it stays open and offers to try again; closing it cancels the build.

The flake only sees files that git tracks, so `git add` new files before rebuilding (see [Troubleshooting](#troubleshooting)).

### Building on the VPS

```bash
rebuild remote           # build on the VPS, activate locally
rebuild remote boot
```

`rebuild remote` passes `--build-host vps-builder --use-substitutes` to nh. The VPS does the build and fetches from the binary caches itself, rather than the laptop uploading those paths, and only the result is copied back. That saves a laptop on battery from a long compile.

Some details:

- The builder is an unprivileged `nixbuilder` user on the VPS, reached through the `vps-builder` ssh alias. It is not a nix trusted user.
- The VPS signs what it builds with its `vps-1` key. The public half is trusted in [daemon.nix](../nix/modules/nix/daemon.nix), and it is not a substituter: only paths nh copies back are checked against it.
- The script checks first that the build host answers ssh within 5 seconds, and fails instead of quietly building locally.
- The build host comes from the HM option `rebuild.buildHost`. It is `null` on servers (wisp doesn't trust `erik` in nix and has no builder key), which turns `rebuild remote` off there.
- nh refuses `--dry` together with a build host.

The VPS itself is not managed by this flake. Check its state on the machine (`ssh vps`).

### When to use `boot` instead of `switch`

`switch` activates the new system inside the running session. That is fine for almost everything, but changing or disabling the display manager kills the running graphical session halfway through the switch. Sway hosts log in through greetd and X hosts through LightDM, so for anything that touches those:

```bash
rebuild boot && reboot
```

The same goes for any change you would rather not apply to a live session (kernel, initrd, a different WM stack).

## Updates

### Seeing what would change

```bash
updates
```

`updates` ([flake-tools.nix](../nix/modules/nix/nh/flake-tools.nix)) answers "if I bumped every input now, which of my installed packages would change version?". It evaluates this host against the latest inputs with `--recreate-lock-file --no-write-lock-file`, so `flake.lock` is never touched and nothing is built. Then it compares the new closure's derivations with `/run/current-system` and lists each package whose running version would disappear, as `name  old -> new`.

The same script feeds waybar. A user timer, `updates-check`, runs it 5 minutes after login and then hourly, at nice 19, and writes JSON to `~/.cache/updates/waybar.json` through a temp file. The `custom/updates` waybar module ([waybar.nix](../nix/modules/programs/waybar.nix)) only reads that cache, so the bar shows a package icon and a count, with the list in the tooltip. A failed run (offline, say) keeps the last result.

```bash
systemctl --user start updates-check     # refresh the bar now
journalctl --user -u updates-check       # why the count looks wrong
```

### Updating

The owner bumps `flake.lock` by hand, on purpose: an update is a decision, not something a tool or agent should do on the side. When you want one:

```bash
flake-update             # nix flake update in ~/dotfiles, from any directory
flake-update nixpkgs     # extra args go to nix flake update
rebuild
```

Commit `flake.lock` once the host works.

## Garbage collection and the store

Cleanup is system-side ([nh.nix](../nix/modules/nix/nh/nh.nix)): `programs.nh.clean` runs `nh clean all --keep-since 7d --keep 5` as root on nh's weekly timer. Running it as root means it also prunes old system generations, not only the user profile. It is skipped on battery.

Store deduplication ([daemon.nix](../nix/modules/nix/daemon.nix)) is a weekly `nix-optimise` at Monday 03:00, ordered after `nh-clean` so it doesn't hash paths GC is about to delete. It is used instead of `auto-optimise-store`, which slows every store write. It also only runs on AC, at idle CPU priority with a 2 GB memory cap, because the timer is persistent and a missed run catches up while the laptop is in use.

Other daemon settings worth knowing:

| Setting | Why |
|---|---|
| `min-free` 5 GiB / `max-free` 20 GiB | GC during a build when the disk runs low, not only weekly |
| `daemonCPUSchedPolicy = "batch"` | builds yield to interactive work, but still progress under a game |
| `connect-timeout = 5`, `fallback = true` | an unreachable cache fails fast and builds locally instead of hanging |
| nix-community cachix | extra substituter |
| channels off | everything comes from the flake |

On EFI hosts systemd-boot keeps at most 10 entries by default, because the 512 MB ESP fills up with kernels and initrds before `nh clean` gets to old generations.

To free space right now: `sudo nh clean all --keep 3` (or any nh clean arguments).

## Custom packages

Packages that aren't in nixpkgs live in `nix/packages/<name>/package.nix` (currently `bokio`, `chromium-extensions`, `claude-usage`, `codex-usage`, `geforcenow`, `hx-edit`, `install-host`, `update-debs`, `update-extensions`). [pkgs-by-name.nix](../nix/modules/nix/flake/pkgs-by-name.nix) picks each one up with `lib.packagesFromDirectoryRecursive`, so adding a directory is enough. Each package shows up twice:

- as a flake package: `nix build .#hx-edit`, `nix run .#update-debs`;
- as `pkgs.local.<name>` on every host, through `flake.overlays.default`. That overlay calls the package with the host's own `pkgs`, so host overlays and nixpkgs config apply to it too.

### Packages from "latest" URLs

Some vendors only publish an unversioned "latest" download (usually a `.deb`). Nix needs a fixed hash, so such a package keeps `version`, `url`, `hash` and `etag` in a sibling `source.json` that `package.nix` reads with `lib.importJSON`. No package needs this right now, but the tooling stays for the next one. When the vendor ships a new file under the same URL, the build fails with a hash mismatch until `source.json` is refreshed:

```bash
nix run .#update-debs
```

[update-debs](../nix/packages/update-debs/package.nix) walks every `nix/packages/*/source.json`. It skips the download when the server's etag hasn't changed. Otherwise it prefetches the file, reads the version from the `.deb` and rewrites `source.json`, printing one line per real change. One package failing (a vendor outage) doesn't stop the others, but the exit code is non-zero. Run it from inside the repo.

You rarely need to run it by hand: [update-debs.yml](../.github/workflows/update-debs.yml) does it daily (see [CI](#ci)) and opens a PR.

Chromium's extensions are pinned in [extensions.json](../nix/packages/chromium-extensions/extensions.json), because ungoogled-chromium ignores update URLs. `nix run .#update-extensions` refreshes them from the Chrome Web Store and GitHub; the same workflow runs it and puts the changes in the same PR.

## Checking changes

Evaluation is the main check. It catches nearly every mistake in a module (typos, missing options, conflicting definitions, assertions) without building anything:

```bash
nix flake check --no-build
```

That evaluates every host, plus some eval-only systems the installer adds: one per WM stack, one with every optional feature, and a consistency check of the installer's registry. So stacks no host uses (EXWM, i3) can't quietly rot. Build those only with `--no-build`.

A few checks are real builds, which `--no-build` skips, so build them on their own:

```bash
nix build .#checks.x86_64-linux.{deadnix,shellcheck,scripts,mail-move}
```

| Check | What it does |
|---|---|
| `deadnix` | unused bindings in every `.nix` file under `nix/` except `nix/secrets` |
| `shellcheck` | every `.sh` under `nix/assets`, `nix/tools`, `.claude`, `.github/ci`, plus `.githooks/*` |
| `scripts` | builds `update-debs`, `update-extensions`, `claude-usage`, `codex-usage` and `bokio`; `writeShellApplication` runs shellcheck on them |
| `mail-move` | a dry-run regression test of the mail mover on a fake maildir |
| `den-aspects` | a host whose name matches no host file (see [Troubleshooting](#troubleshooting)) |

These are defined in [lint.nix](../nix/modules/nix/flake/lint.nix) and [topology.nix](../nix/modules/hosts/topology.nix). The only unit tests are the installer's pytest suite, which runs when you `nix build .#install-host`.

New shell scripts in those directories are shellchecked, so give each one a shebang or a `# shellcheck shell=bash` line.

To reproduce CI exactly, including the secrets stubs, run [ci-check.sh](../.github/ci/ci-check.sh). It copies the tracked files (and new staged ones) to a temp dir, swaps in the stubs and runs the flake check there, so it works even on a locked clone and catches a missing stub. (In Claude Code, `/check` and `/check ci` wrap these steps.)

### Formatting

```bash
nix fmt                  # whole tree
nix fmt path/to/file.nix
```

The formatter is [nixfmt-if-clean.sh](../nix/tools/nixfmt-if-clean.sh), not plain nixfmt. It formats a file only if its committed version is already nixfmt-clean, or if it is new. Some files, mainly the keybinding tables, are aligned by hand, and nixfmt would flatten them. That is also why CI has no nixfmt check.

### Dev shell

`nix develop` ([dev-shell.nix](../nix/modules/nix/flake/dev-shell.nix)) gives you the tools CI and the hooks use: nixfmt, deadnix, shellcheck, nixd, sops, ssh-to-age, git-crypt, and Python with urwid and pytest for the installer.

## CI

All workflows are in [.github/workflows](../.github/workflows). Actions are pinned to commit SHAs.

| Workflow | When | What |
|---|---|---|
| [eval.yml](../.github/workflows/eval.yml) | push to `main`, every PR, manual | the stylix palettes (`build-palettes.sh`), flake check `--no-build`, the four lint checks, `nix build .#install-host` |
| [build.yml](../.github/workflows/build.yml) | weekly (Mon 04:00 UTC), manual | builds wisp's full system and every flake package |
| [update-debs.yml](../.github/workflows/update-debs.yml) | daily (05:00 UTC), manual | runs `update-debs` and `update-extensions`, builds what changed, opens a PR |
| [dependabot.yml](../.github/dependabot.yml) | monthly | one grouped PR bumping the pinned actions |

Why each one exists:

- **eval** is the regression check. Branches are checked through their PR only, so a push to a PR branch doesn't run it twice.
- **build** catches what evaluation can't see: a hash mismatch, or a package that no longer builds. It builds wisp because the server has the smallest closure and fits on a runner's disk.
- **update-debs** opens (or updates) a PR on the `update-debs` branch that changes only `nix/packages/*/source.json` and `chromium-extensions/extensions.json`. PRs opened with the default `GITHUB_TOKEN` don't start other workflows, so eval.yml doesn't run on them; the job has already built every changed package, so a green job is the check. If any package failed to update, the job still opens the PR for the rest and then fails.
- **dependabot** PRs are merged by hand.

### Secrets in CI

CI has no git-crypt key (the repo is public and the key can't be rotated). Every workflow first runs [stub-secrets.sh](../.github/ci/stub-secrets.sh), which goes through the tracked `nix/secrets` files:

- each git-crypt file must really be ciphertext, or the job fails with "committed in plaintext";
- each encrypted `<name>.nix` is replaced by `.github/ci/<name>-stub.nix` (same shape, dummy values), or the job fails because the stub is missing;
- `secrets.yaml`, if present, must be sops-encrypted.

So a new encrypted file needs a stub, and a module that names a host from the inventory needs that host in [hosts-stub.nix](../.github/ci/hosts-stub.nix). Which file is protected how is decided in one place, [secrets-lib.sh](../.github/ci/secrets-lib.sh), shared by the CI step, `ci-check.sh` and the pre-commit hook.

## Git hooks

The hooks are tracked in [.githooks](../.githooks). Home Manager points `core.hooksPath` at them for `~/dotfiles` ([git.nix](../nix/modules/programs/git.nix)). A fresh clone elsewhere won't use them until you run `git config core.hooksPath .githooks`.

| Hook | Refuses |
|---|---|
| `pre-commit` | a staged `nix/secrets` file that isn't git-crypt ciphertext (or sops, for `secrets.yaml`); a new `nix/secrets/<name>.nix` without a CI stub |
| `pre-push` | untracked `.nix` files under `nix/`; a failing deadnix build |

The pre-commit check matters most: a clone without git-crypt set up would otherwise commit plaintext into a public repo. `pre-push` is deliberately cheap and doesn't evaluate anything. Skip it with `SKIP_DOTFILES_PREPUSH=1 git push`.

Git is also set to pull with rebase.

## Secrets

The repo is public, so anything private lives in `nix/secrets/`, outside `nix/modules/`. There are two mechanisms, for two kinds of data.

| | git-crypt | sops-nix |
|---|---|---|
| For | private data needed at eval time: the LAN inventory, mail aliases | real secrets: passwords, tokens, keys |
| Ends up in the nix store? | yes (world-readable), so nothing truly secret | no; decrypted at activation |
| Files | every file in `nix/secrets/` except the exceptions listed in its `.gitattributes` | `nix/secrets/secrets.yaml` |
| Used as | `import`ed like any `.nix` file | `config.sops.secrets.<name>.path` at runtime |

**git-crypt.** `nix/secrets/.gitattributes` encrypts every file in the directory except the ones it names (`.gitattributes`, `.sops.yaml`, `secrets.yaml`). Modules import the inventory at eval time, so the repo must be unlocked to evaluate or rebuild:

```bash
git-crypt unlock ~/.config/git-crypt/dotfiles.key
git-crypt status nix/secrets      # check after adding a file
```

**sops-nix** ([sops.nix](../nix/modules/nix/sops.nix), part of every host's base config) does nothing until `nix/secrets/secrets.yaml` exists. Each host decrypts with an age key derived from its SSH host key. The recipients (an admin key plus one key per host) are listed in `nix/secrets/.sops.yaml`, so add a host's key there before giving it secrets. Run `sops` from inside `nix/secrets/`.

Never hardcode a LAN IP in a module; read it from `systemConstants.network.hosts`. The step-by-step procedure, including the CI stub, is in the [add-secret skill](../.claude/skills/add-secret/SKILL.md).

## Troubleshooting

**`error: undefined variable` (or a module that seems not to exist).** The file isn't tracked by git. Flakes only see tracked files, and every `.nix` file under `nix/modules/` is imported automatically, so a new file does nothing until you `git add` it. `git status` shows it; the pre-push hook refuses to push it.

**"boot loader not configured" (or a missing root file system) for one host.** The host's name in [topology.nix](../nix/modules/hosts/topology.nix) (`den.hosts.x86_64-linux.<host>`) doesn't match the `den.aspects.<host>` name in its host file. den then applies an empty aspect, so none of the host's config is used and evaluation fails far from the cause. `checks.den-aspects` names the host. Fix the spelling so both match exactly.

**Evaluation fails inside `nix/secrets/` or the inventory is garbage.** The repo is locked, so modules are importing git-crypt ciphertext. Unlock it (see [Secrets](#secrets)). CI and `ci-check.sh` use stubs and don't need this.

**Hash mismatch building a package with a `source.json`.** The vendor replaced the file behind its "latest" URL. Run `nix run .#update-debs` and commit the changed `source.json`, or merge the open `update-debs` PR.

**The desktop died during `rebuild`.** The switch changed or restarted the display manager (greetd on sway hosts, LightDM on X hosts), which kills the session. The new generation is still installed; log in again. Next time, use `rebuild boot` and reboot for display-manager changes.

**`The option ... has conflicting definition values`.** You assigned a value that nixpkgs (or another module) also sets at normal priority, for example `xdg.portal.wlr.enable`, which the sway module sets. Use `lib.mkForce value` to win, or `lib.mkDefault` in the module that should lose.

**`rebuild remote` says it cannot reach the build host.** The VPS doesn't answer ssh within 5 seconds (offline, or the VPS is down). Run plain `rebuild` to build locally. On servers it is disabled on purpose.

**`updates` fails or the waybar count is stale.** It needs the network to fetch the latest inputs, and an evaluation error in the working tree also breaks it, because it evaluates `~/dotfiles` as it is. Run `updates` in a terminal to see the error.

**CI says a secrets file is "committed in plaintext".** It was committed from a clone without git-crypt set up. Unlock the repo, re-add the file so it is stored encrypted, and commit again. The pre-commit hook catches this locally if hooks are active.
