#!/usr/bin/env bash
# Build the stylix palettes that evaluation reads back (import from
# derivation). `nix flake check --no-build` can't build them itself, so on a
# store without them it fails with "palette.json.drv is not valid". Reading
# every host's config.theme builds the ones its theme needs.
set -euo pipefail
nix eval --json .#nixosConfigurations --apply \
  'builtins.mapAttrs (_: h: builtins.mapAttrs (_: u: u.theme) (h.config.home-manager.users or { }))' \
  >/dev/null
