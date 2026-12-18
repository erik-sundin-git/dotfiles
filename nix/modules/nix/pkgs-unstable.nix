{ inputs, lib, ... }:
let
  # One nixpkgs-unstable per system for the whole flake. Built inside the
  # module it would be re-imported for every host and again in each host's HM.
  pkgsUnstableFor = lib.genAttrs lib.systems.flakeExposed (
    system:
    import inputs.nixpkgs-unstable {
      inherit system;
      config.allowUnfree = true;
    }
  );
in
{
  # The `pkgsUnstable` module argument, for NixOS and HM alike.
  # generic.systemConstants imports it, so consumers get it from there.
  flake.modules.generic.pkgsUnstable =
    { pkgs, ... }:
    {
      _module.args.pkgsUnstable = pkgsUnstableFor.${pkgs.stdenv.hostPlatform.system};
    };
}
