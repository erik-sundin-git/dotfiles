---
name: add-secret
description: Add private data or a secret to the dotfiles - a LAN IP, API token, password, key, alias list, or any new file under nix/secrets/. Decides between git-crypt (data that may land in the nix store) and sops-nix (real runtime secrets), and covers the CI stub, the sops recipients and the checks. Use whenever the user wants to store, hide, encrypt or reference something private from a module, or says "add a secret", "put this token somewhere safe", "sops", "git-crypt".
---

# Add a secret

The repo is public. `nix/secrets/` sits outside `nix/modules/`. Never commit plaintext credentials and never hardcode a LAN IP in a module.

## 1. Choose the mechanism

- **git-crypt**: data a module needs at *eval time*, which therefore ends up in the world-readable nix store: the LAN inventory (`hosts.nix`), the mail aliases (`mail.nix`). Not for real secrets.
- **sops-nix**: runtime secrets (passwords, tokens, keys). The value stays out of the nix store; a module reads `config.sops.secrets.<name>.path` at runtime.

If the value would be harmful in a public store path, it is a sops secret.

## 2a. git-crypt data

1. The repo must be unlocked: `git-crypt unlock ~/.config/git-crypt/dotfiles.key`. If it is locked, stop and ask; don't unlock it unasked.
2. Create `nix/secrets/<name>.nix`. `nix/secrets/.gitattributes` encrypts **every** file in the directory except `.gitattributes`, `.sops.yaml` and `secrets.yaml`, so no attribute edit is needed. (A new *unencrypted* exception would need both `.gitattributes` and `secrets_kind` in `.github/ci/secrets-lib.sh`, which the CI stub step, `/check ci` and the pre-commit hook share.)
3. `git add` it, then confirm with `git-crypt status nix/secrets` that it shows as encrypted.
4. Import it from a module (see how `systemConstants.network.hosts` imports `hosts.nix`). For reference, `hosts.nix` is `{ <name> = { ip; user ? "erik"; vnc ? null; }; }` (`vnc` is an out-of-band console for the `vnc <host>` command, `shell/vnc.nix`), and `homeManager.ssh` (`shell/ssh.nix`) turns every entry into an ssh `matchBlock`, so `ssh <host>` reaches it.
5. **CI stub (required).** CI has no key, so `.github/ci/stub-secrets.sh` swaps every encrypted `nix/secrets/<name>.nix` for `.github/ci/<name>-stub.nix` and fails with "encrypted, but ... stub is missing" or "committed in plaintext". Write the stub with the same shape and dummy values (hosts use RFC 5737 addresses such as `192.0.2.x`); only keys that modules reference by name are needed. `git add` it.
6. A **new host** referenced by name in a module (for example nomad's port forward) needs that key in `.github/ci/hosts-stub.nix` too.
7. Don't run `nix flake check` mid-task; tell the user to run `/check`.

## 2b. sops secret

1. `nix/modules/nix/sops.nix` (imported by `commonConfig`) stays inactive until `nix/secrets/secrets.yaml` exists. `secrets.yaml` is exempt from git-crypt (sops encrypts it); CI checks that it has a `sops:` header.
2. Recipients live in `nix/secrets/.sops.yaml`: the admin age key plus one key per host that decrypts. Get a host's key on that host with `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub` and add it to `keys` and to the `creation_rules` age list. Only nomad has one so far, so add the host's key *before* giving it secrets. After changing recipients, run `sops updatekeys secrets.yaml` from `nix/secrets/`.
3. **Run `sops` from `nix/secrets/`** (`cd nix/secrets && sops secrets.yaml`), or the creation rules won't match.
4. Declare it in a module: `sops.secrets.<name> = { };` (add `owner`/`mode` if a service user reads it) and use `config.sops.secrets.<name>.path`. The module must not read the value at eval time.
5. Hosts decrypt with `/etc/ssh/ssh_host_ed25519_key`, so a secret only works on hosts whose key is a recipient.

Credentials that are per-host and interactive (the Proton Bridge password) live in gnome-keyring instead; see the `mail` skill.
