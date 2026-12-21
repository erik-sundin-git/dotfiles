---
name: add-host
description: Add a new NixOS host to the flake by hand, without the live ISO - topology entry, den host file, profile, stateVersion, CI hosts stub, sops age key. Use whenever the user wants a new machine, VM or server in the config, copies a host, or asks why a new host evaluates with "boot loader not configured". For a real install onto hardware, use the install-host skill (ISO installer) instead.
---

# Add a host by hand

For installing onto real hardware use the ISO and the `install-host` skill; it generates all of this (and `_hardware.nix`). Do it by hand for a host that already exists, a VM, or to copy a host's setup. Read an existing host as the template: `hosts/wisp/wisp.nix` (server), `hosts/nomad/nomad.nix` (laptop).

## Steps

1. **Topology**: add `den.hosts.x86_64-linux.<host> = { };` to `hosts/topology.nix`, **above** the line `# install-host inserts new hosts above this line`. Keep that anchor line.
2. **Host file** `hosts/<host>/<host>.nix` defining `den.aspects.<host>.nixos = { ... }: { ... }`. The name must match the topology entry exactly: a mismatch silently applies nothing and fails with "boot loader not configured" (`checks.den-aspects` catches it). Use `inputs.self.modules.nixos.<name>` imports, e.g. `imports = with inputs.self.modules.nixos; [ laptopBaseProfile swayfxStack ];`.
3. **Profile** (exactly one): `laptopBaseProfile`, `desktopBaseProfile` (add a WM stack yourself), `vmProfile` (xfceStack plus guest agents) or `serverProfile`. Don't also import the home-manager NixOS module. Only one WM stack per host.
4. Set `systemConstants.system.host = "<host>";` (the profile sets `type`).
5. Set `system.stateVersion` to the release being installed (it records the install release; never change it later).
6. **Hardware**: `hosts/<host>/_hardware.nix` (the `_` prefix keeps import-tree away; import it explicitly) from `nixos-generate-config`, and a `diskLayout` (`nix/modules/profiles/disk-layout.nix`) or a hand-written `fileSystems`. Optionally a nixos-hardware module. Non-EFI hosts set `commonConfig.bootEFI = false`.
7. `git add` every new file (flakes only see tracked files).
8. **CI**: if any module refers to the host by name in `systemConstants.network.hosts`, add the key to `.github/ci/hosts-stub.nix`. The real `nix/secrets/hosts.nix` (git-crypt) gets its address and `user`/`vnc` there; see `add-secret`.
9. **sops**: if the host will use sops secrets, add its age key to `nix/secrets/.sops.yaml` (`ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub` on the host) and run `sops updatekeys` from `nix/secrets/`.
10. **Docs**: add the host to the table in `AGENTS.md`.
11. **Check**: `nix run .#install-host -- --dry-run --repo . --skip-preflight` evaluates and rolls back without root; for a plain evaluation, `nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`. Don't run full builds or `nix flake check` mid-task; tell the user to run `/check` and `rebuild` (on the host, `nh os switch ~/dotfiles#<host>`).
