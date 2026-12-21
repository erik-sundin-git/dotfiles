{ inputs, ... }:
{
  # Battle.net on gaming hosts, through umu-launcher (battlenet-umu flake).
  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgsUnstable,
      ...
    }:
    {
      # Off on nomad: Battle.net through umu-launcher, unused there
      options.gaming.battlenet = lib.mkEnableOption "Battle.net via umu-launcher" // {
        default = true;
      };

      config = lib.mkIf config.gaming.battlenet {
        # Stable umu-launcher (1.4.0) can fail the SteamRT4 bootstrap's digest
        # validation, which breaks Battle.net. mkBefore: host overlays (xps's
        # nvidia-offload wrapper) then wrap this one via prev.
        nixpkgs.overlays = lib.mkBefore [
          (_final: _prev: { umu-launcher = pkgsUnstable.umu-launcher; })
        ];

        home-manager.sharedModules = [
          inputs.battlenet-umu.homeModules.default
          {
            programs.battlenet-umu = {
              enable = true;
              # Stable's GE-Proton11-1: the client (2.53) segfaults in
              # battle.net.dll right after the login page loads
              games = [
                {
                  name = "Battle.net";
                  proton = pkgsUnstable.proton-ge-bin;
                }
              ];
            };
          }
        ];
      };
    };
}
