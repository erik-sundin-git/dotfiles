{ config, ... }:
{
  # `nix flake check` ignores homeConfigurations; as a check the vps home is
  # evaluated (and built without --no-build) like the NixOS hosts.
  perSystem =
    { ... }:
    {
      checks.home-vps = config.flake.homeConfigurations.vps.activationPackage;
    };
}
