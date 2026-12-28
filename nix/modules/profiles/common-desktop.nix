{ inputs, ... }:
{
  flake.modules.nixos.commonDesktop =
    {
      config,
      pkgs,
      pkgsUnstable,
      ...
    }:
    let
      kb = config.systemConstants.keyboard;
      isLaptop = config.systemConstants.system.type == "laptop";
    in
    {
      imports = with inputs.self.modules.nixos; [
        commonConfig
        memory
        devTools
        pulseaudio
        chromiumSearch
      ];

      config = {
        # alacritty comes with the WM stacks (EXWM uses vterm instead)
        home-manager.sharedModules = with inputs.self.modules.homeManager; [
          desktopHome
          nmtui
          desktopApps
          fileSearch
          vpn
        ];

        services.xserver.enable = true;
        services.xserver.xkb = {
          layout = kb.layout;
          variant = "";
          options = kb.options;
        };

        environment.systemPackages = with pkgs; [
          xinit
        ];

        hardware.graphics.enable32Bit = true;

        users.users.${config.systemConstants.userName}.extraGroups = [ "video" ];

        programs.ssh.askPassword = "${pkgsUnstable.openssh-askpass}/libexec/gtk-ssh-askpass";
        services.udev.packages = [ pkgs.brightnessctl ];
        # Opens 1714-1764 on every interface; keep it off roaming laptops
        programs.kdeconnect.enable = !isLaptop;
        programs.dconf.enable = true;
        services.gnome.gnome-keyring.enable = true;
        security.rtkit.enable = true;
        services.pipewire.enable = false;
        services.flatpak.enable = true;
        services.fwupd.enable = true;
        services.speechd.enable = false;
        # Firmware policy for desktops (was hidden in the bluetooth module, so
        # it depended on the stack); servers keep redistributable only
        hardware.enableAllFirmware = true;

        services.printing.enable = true;
        # cups-browsed (on by default with avahi) has a history of remote
        # holes; CUPS's driverless IPP queues find printers through avahi
        # without it
        services.printing.browsed.enable = false;
        # Network printer discovery for CUPS
        services.avahi = {
          enable = true;
          nssmdns4 = true;
        };

        # Thunar mounts and trash need gvfs + udisks2; tumbler for thumbnails
        programs.thunar.enable = true;
        services.gvfs.enable = true;
        services.udisks2.enable = true;
        services.tumbler.enable = true;

        # The portal and Firefox (desktopHome) are avoided too. Firefox's main
        # process is .firefox-wrappe; its children are "Isolated Web Co",
        # "Web Content", "Privileged Cont" and "WebExtensions".
        memory.earlyoomAvoid = [
          "\\.xdg-desktop-po"
          "firefox"
          "\\.firefox-wrappe"
          "Isolated.Web.Co"
          "Web.Content"
          "Privileged.Cont"
          "WebExtensions"
        ];

        xdg.portal = {
          enable = true;
          extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
          # Pre-1.17 behaviour (first portal found); sway overrides this via config.sway
          config.common.default = "*";
        };

        # The laptop/desktop base profiles bring no window manager; without a
        # stack LightDM has no session to start and loops back to the greeter
        assertions = [
          {
            assertion = config.services.displayManager.sessionData.sessionNames != [ ];
            message = "No desktop session: import a WM stack (stacks/*-stack.nix) next to the profile.";
          }
        ];
      };
    };
}
