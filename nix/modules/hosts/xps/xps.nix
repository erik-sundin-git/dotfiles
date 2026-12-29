# Dell XPS 15 7590. The rest of the host is in this directory: the GTX 1650
# (nvidia.nix), power (power.nix) and the disks (_hardware.nix).
{ inputs, ... }:
{
  den.aspects.xps.nixos =
    { config, pkgs, ... }:
    {
      imports = with inputs.self.modules.nixos; [
        inputs.nixos-hardware.nixosModules.dell-xps-15-7590-nvidia
        laptopBaseProfile
        swayfxStack
        gaming
        intelGen9Graphics
        music
        ./_hardware.nix
      ];

      systemConstants.system.host = "xps";
      system.stateVersion = "26.05";

      services.hardware.bolt.enable = true;

      # Reachable over ssh, unlike the other laptops (commonConfig closes 22)
      services.openssh.openFirewall = true;
      services.openssh.settings.PasswordAuthentication = true;

      # Readable console on the 4K panel (the 7590 module sets earlySetup)
      console = {
        font = "ter-v32n";
        packages = [ pkgs.terminus_font ];
      };

      chatgpt.remoteControl.enable = true;

      home-manager.users.${config.systemConstants.userName} = {
        imports = with inputs.self.modules.homeManager; [
          gh
          dellU2722d
          chromium
          emacsYoutube
          mail
          notmuchMailMcp
          orgMcp
        ];

        # Proton sync rollout, see programs/mail/mail.nix (5 = full two-way sync incl. spam)
        mailSync.stage = 5;

        notmuchMailMcp = {
          enable = true;
          allowedTags = [ "clanker" ];
        };

        orgMcp = {
          enable = true;
          demo = false;
        };

        selectedTheme = "stylix";
        stylixWallpaper = "planets.png";
        # The built-in panel is OLED: its bar stays true black, the Dell's
        # gets the stylix one
        waybarOledOutputs = [ "eDP-1" ];
        # Emacs in the stylix palette instead of ef-bio
        emacs.systemTheme = true;
        # x86_pkg_temp
        systemConstants.thermalZonePath = "/sys/class/thermal/thermal_zone12/temp";
      };
    };
}
