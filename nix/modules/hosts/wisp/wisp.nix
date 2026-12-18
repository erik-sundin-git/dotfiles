{ inputs, ... }:
{
  den.aspects.wisp = {
    nixos =
      { ... }:
      {
        imports = with inputs.self.modules.nixos; [
          serverProfile
          ./_hardware.nix
        ];

        systemConstants.system.host = "wisp";
        system.stateVersion = "25.11";
      };
  };
}
