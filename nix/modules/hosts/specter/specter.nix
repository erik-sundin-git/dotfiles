{ inputs, ... }:
{
  den.aspects.specter = {
    nixos =
      { config, ... }:
      {
        imports = with inputs.self.modules.nixos; [
          laptopBaseProfile
          swayfxStack
          ./_hardware.nix
        ];

        systemConstants.system.host = "specter";
        system.stateVersion = "25.11";

        home-manager.users.${config.systemConstants.userName} = {
          systemConstants.thermalZonePath = "/sys/class/thermal/thermal_zone8/temp";
        };

        boot.kernelParams = [
          "usbcore.autosuspend=-1"
          "acpi_osi=Linux"
        ];
      };
  };
}
