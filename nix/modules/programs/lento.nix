{ inputs, ... }:

# nixos.lento: the music slow-downer (the lento flake input, from GitHub)
{
  flake.modules.nixos.lento =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        inputs.lento.packages.${pkgs.stdenv.hostPlatform.system}.lento
      ];
    };
}
