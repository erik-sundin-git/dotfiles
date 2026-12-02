{ inputs, ... }:
{
  # `install-host`: the installer TUI (nix/packages/install-host), with the
  # flake's disko so partitioning matches nixos.diskLayout.
  flake.modules.nixos.installHost =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        (pkgs.local.install-host.override {
          inherit (inputs.disko.packages.${pkgs.stdenv.hostPlatform.system}) disko;
        })
      ];
    };
}
