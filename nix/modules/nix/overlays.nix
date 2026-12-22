{ inputs, ... }:
{
  # The one overlay list (and nixpkgs config), shared by every profile, the
  # live ISO and the standalone vps home (hosts/vps/vps.nix). Generic because
  # NixOS and standalone HM have the same nixpkgs.* options; not for HM inside
  # NixOS, where useGlobalPkgs forbids nixpkgs.*.
  flake.modules.generic.nixpkgsOverlays =
    { ... }:
    {
      nixpkgs.config.allowUnfree = true;
      nixpkgs.overlays = [
        inputs.self.overlays.default
        inputs.nur.overlays.default
      ];
    };
}
