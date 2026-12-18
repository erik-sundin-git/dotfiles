# Using this repo without the key

This flake runs the owner's machines, and part of it is private. This page is
for everyone else: what works from a plain clone, and how to fork it and run
it on your own hardware.

## Why a plain clone doesn't evaluate

The repo is public, but a few files are not: the LAN inventory
(`nix/secrets/hosts.nix`) and the mail aliases (`nix/secrets/mail.nix`). They
are encrypted with [git-crypt](https://github.com/AGWA/git-crypt), and every
host imports `hosts.nix` (it becomes `systemConstants.network.hosts`, which
the ssh config is built from). Without the key, those files are binary
ciphertext, so any evaluation stops with a parse error in that file, showing
`GITCRYPT` followed by binary garbage:

```
error: syntax error, unexpected end of file
       at .../nix/secrets/hosts.nix:1:2:
            1|  GITCRYPT ...
```

That error means "this needs the key", not "the repo is broken". There are
three ways forward, depending on what you want.

| You want to | Do this |
|---|---|
| Read the setup or check that it evaluates | [Evaluate with the stubs](#evaluate-with-the-stubs) |
| Reuse a module in your own config | [Borrow modules](#borrow-modules) |
| Run this config on your own machines | [Fork it](#fork-it) |

## Evaluate with the stubs

Every encrypted file has a harmless stand-in in `.github/ci/` with the same
shape and made-up values (`hosts-stub.nix`, `mail-stub.nix`). CI has no key
either, and uses them. To do the same locally (you need Nix with flakes
enabled):

```bash
.github/ci/ci-check.sh
```

It copies the tracked files to a temp directory, swaps in the stubs and runs
`nix flake check --no-build`, which evaluates every host and the installer
test systems. Your checkout is not touched. This is the quickest way to see
that the flake works and to poke at it, but it doesn't give you a system to
install.

## Borrow modules

Most modules don't depend on anything private. The practical way to reuse one
is to copy the file into your own flake and adapt it. Things to know first:

- Files are flake-parts modules that *define* named modules
  (`flake.modules.homeManager.waybar = { ... }`), not plain NixOS/HM modules.
  Take the inner module (the value after `=`) for a classic config. See
  [architecture.md](architecture.md).
- Many UI modules read `config.theme` (the palette, from
  [`theme/theme.nix`](../nix/modules/theme/theme.nix)) and module arguments
  such as `hexToRgba` or `swayBindingsData` that other modules inject. Copy
  those along or replace the references with your own values.
- `systemConstants` (keyboard layout, host type, the LAN inventory) comes
  from [`system-constants.nix`](../nix/modules/system-constants/system-constants.nix).

## Fork it

This gets you the whole setup (stacks, themes, the installer ISO) on your own
machines. Budget an hour; most of it is replacing the owner's identity.

### 1. Replace the encrypted files with your own

Set up your own git-crypt key, so the encryption rules, the CI stub check and
the pre-commit hook keep working unchanged:

```bash
git-crypt init                                   # a new key for your fork
git-crypt export-key ~/.config/git-crypt/dotfiles.key   # keep it out of the repo, back it up
cp .github/ci/hosts-stub.nix nix/secrets/hosts.nix
cp .github/ci/mail-stub.nix  nix/secrets/mail.nix
git add nix/secrets && git-crypt status nix/secrets     # both should say "encrypted"
```

Then edit `nix/secrets/hosts.nix` to list your own machines
(`{ <name> = { ip = "..."; }; }`; every entry becomes an `ssh <name>` alias).
`mail.nix` only matters if a host imports the mail module; the stub is fine
otherwise. Commit, and the files are stored encrypted with *your* key.

Without git-crypt you can keep them as plaintext instead, but then remove the
`* filter=git-crypt` line from `nix/secrets/.gitattributes`, and expect CI's
stub step ([`stub-secrets.sh`](../.github/ci/stub-secrets.sh)) and the
pre-commit hook to refuse plaintext secrets until you change them.

The sops recipients in `nix/secrets/.sops.yaml` are the owner's age keys.
sops is inactive until a `nix/secrets/secrets.yaml` exists; replace the keys
with yours before you create one (the
[add-secret skill](../.claude/skills/add-secret/SKILL.md) has the steps).

### 2. Remove the owner's access (do this before installing)

These are trust settings. Left in, they give the owner a way into your
machines or into your Nix store:

| What | Where | Change it to |
|---|---|---|
| The owner's ssh public key, authorized for the main user | [`profiles/profiles.nix`](../nix/modules/profiles/profiles.nix) (`openssh.authorizedKeys`) | your own public key |
| The owner's build server key (`vps-1`), trusted for signed store paths | [`nix/daemon.nix`](../nix/modules/nix/daemon.nix) (`extra-trusted-public-keys`) | remove it (or your own builder's key) |
| `rebuild remote`'s build host, `vps-builder` | `rebuild.buildHost` in [`nix/nh/rebuild.nix`](../nix/modules/nix/nh/rebuild.nix) | `null`, or your own builder |

### 3. Make it yours

- **User name.** Change the default of `systemConstants.userName` in
  [`system-constants.nix`](../nix/modules/system-constants/system-constants.nix).
  Every module reads it: the user account, the Home Manager user, sshd's
  `AllowUsers`, the nix trusted user, groups, and the installer (which reads
  it from the new host's config).
- **Git identity.** `adminName` and `adminEmail` in
  [`system-constants.nix`](../nix/modules/system-constants/system-constants.nix)
  become your git author name and email.
- **Keyboard and locale.** The keyboard layout is in `systemConstants`; the
  time zone and Swedish `LC_*` formats are in
  [`profiles/common-config.nix`](../nix/modules/profiles/common-config.nix).
- **The installer** clones the owner's repo: point `REPO_URL` in
  [`install_host/repo.py`](../nix/packages/install-host/install_host/repo.py)
  at your fork.

### 4. Hosts

The folders in `nix/modules/hosts/` are the owner's machines, with their
hardware configs. Delete them (or keep one as an example), together with
their lines in [`hosts/topology.nix`](../nix/modules/hosts/topology.nix);
keep `live-iso/`, which is the installer ISO. The flake evaluates fine with
no hosts at all. CI's weekly
[`build.yml`](../.github/workflows/build.yml) builds `wisp`: point it at one
of your hosts once you have one.

Then add yours. The easiest way is the installer: push your fork, build the
ISO (`nix build .#iso`), boot it on the target machine and run
`install-host`. It clones your fork, asks for your git-crypt key (copy it to
`/home/nixos` or a USB stick), and writes the new host for you. To write a
host by hand instead, see
[hosts-and-installing.md](hosts-and-installing.md#adding-a-host-by-hand).

### 5. Check before the first switch

```bash
nix flake check --no-build      # every host and the installer systems evaluate
```

After the first install, `rebuild` (see [operations.md](operations.md))
switches the host you're on.

## What stays personal

Some choices are the owner's taste rather than requirements, and are easy to
miss: PulseAudio instead of PipeWire, the gaming setup, the Proton mail
pipeline (only on hosts that import `homeManager.mail`), fixed gammastep
times, and the Emacs config in `nix/assets/emacs.d/`. The settled decisions
are listed under Conventions in [AGENTS.md](../AGENTS.md).
