---
name: add-package
description: Add a package (an nixpkgs attribute, or a custom .deb/AppImage package) to a host or shared module in these dotfiles. The nix-add-package launcher (mod+Shift+a) points here with a package name and a target file. Use whenever the user wants to install, add, remove or move a program, app or CLI tool, or says "add htop", "I need X on this machine".
---

# Add a package

The launcher's prompt gives the package name and a target file. If either is missing, ask which package and where.

## nixpkgs package

1. **Confirm the attribute exists** with the nixos MCP server (`nix` tool, `{"action":"info","query":"<pkg>","channel":"<channel>"}`). Use the channel matching the flake's nixpkgs: `flake.nix` pins `nixos-26.05` for `nixpkgs` and `nixos-unstable` for `nixpkgs-unstable`; list channels with `{"action":"channels"}` if unsure. If the exact name is wrong, search (`"action":"search"`) and pick the right attribute; tell the user when it differs from what they typed. Check for a `programs.<name>`/`services.<name>` option too: a module usually beats a bare package when one exists.
2. **Stable or unstable**: use stable `pkgs.<name>` by default. Use `pkgsUnstable.<name>` only when stable lacks it, is too old, or is broken (the module must take `pkgsUnstable` as an argument; it is available wherever `systemConstants` is imported).
3. **Where it goes**: the launcher's targets are the host file (`hosts/<host>/<host>.nix`), `hosts/common/nixos/common-desktop.nix` (system-wide), `programs/desktop-apps.nix` (user apps) and `programs/gaming/gaming.nix`. The authoritative list: `grep -rn claudeLaunchers nix/modules` leads to `programs/Codex-launchers.nix`, whose `labels`/`targets` arrays define the menu. Honor the given target; if none, prefer a host file for one-machine tools, `desktop-apps.nix` for user GUI apps, `common-desktop.nix` for system-wide CLI tools. NixOS-level packages go in `environment.systemPackages`, user ones in `home.packages` (inside the `homeManager` module).
4. **Edit in place**, following the file's style. **Keep `with pkgs;`**: add `name` to an existing `with pkgs; [ ... ]` list; don't rewrite it to `pkgs.name`. Keep lists alphabetical if they already are. Skip it if the package is already present.
5. **New files**: `git add` immediately (flakes only see tracked files).
6. **Don't rebuild** and don't run flake checks or builds. Tell the user to run `rebuild` (or `/check` first).

## Custom package (not in nixpkgs)

1. `nix/packages/<name>/package.nix` is picked up automatically (`packagesFromDirectoryRecursive`): it becomes flake `packages.<name>` and `pkgs.local.<name>` (use that in modules; it is called with the host's own pkgs). `git add` the directory.
2. No package ships a `.deb` right now; the removed curseforge package is a template: `git show 797489e:nix/packages/curseforge/package.nix` (and `electron-deb.nix`, the Electron builder, next to it).
3. If the source is an unversioned "latest" URL, keep `version`, `url`, `hash` and `etag` in a sibling `source.json` that `package.nix` reads with `lib.importJSON`. `nix run .#update-debs` refreshes every `nix/packages/*/source.json` (a failing package doesn't stop the others) and the daily `update-debs.yml` workflow opens a PR; on a hash mismatch, run it or merge that PR. Check `nix/packages/update-debs/package.nix` for the fields it expects.
4. Reference it from the target module like any package (`with pkgs; [ local.<name> ]` keeps the style).
