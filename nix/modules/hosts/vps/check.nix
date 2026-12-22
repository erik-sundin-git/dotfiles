{ config, ... }:
{
  # `nix flake check` ignores homeConfigurations; as a check the vps home is
  # evaluated (and built without --no-build) like the NixOS hosts.
  perSystem =
    { system, ... }:
    {
      checks.home-vps =
        assert system == "x86_64-linux";
        config.flake.homeConfigurations.vps.activationPackage;
    };
}
