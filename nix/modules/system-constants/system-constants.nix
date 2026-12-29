{ inputs, ... }:
{
  flake.modules.generic.systemConstants =
    { config, lib, ... }:
    {
      # pkgsUnstable comes with systemConstants (nix/modules/nix/pkgs-unstable.nix)
      imports = [ inputs.self.modules.generic.pkgsUnstable ];

      options.systemConstants = {
        userName = lib.mkOption {
          type = lib.types.str;
          default = "erik";
          description = ''
            The main (and only) login user: the NixOS account, the Home
            Manager user, sshd's AllowUsers and the nix trusted user. Every
            module reads it from here; a fork changes this default.
          '';
        };
        adminEmail = lib.mkOption {
          type = lib.types.str;
          default = "mail@eriksundin.com";
          description = "Primary email address of the admin user.";
        };
        adminName = lib.mkOption {
          type = lib.types.str;
          default = "Erik Sundin";
          description = "Full name of the admin user.";
        };

        thermalZonePath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Sysfs path to the thermal zone for the CPU temperature shown by waybar, polybar and the EXWM bar. Set to null to disable.";
        };

        wallpaper = lib.mkOption {
          type = lib.types.path;
          # Its own store path, so it doesn't change with every repo edit
          default = "${../../assets/wallpapers/default.jpg}";
          description = "Path to the desktop wallpaper used by sway, i3 and the LightDM greeter.";
        };

        keyboard = {
          layout = lib.mkOption {
            type = lib.types.str;
            default = "se";
            description = "X11/Wayland keyboard layout (xkb).";
          };
          options = lib.mkOption {
            type = lib.types.str;
            default = "ctrl:swapcaps";
            description = "X11/Wayland keyboard options (xkb).";
          };
        };

        network = {
          hosts = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  ip = lib.mkOption {
                    type = lib.types.str;
                    description = "LAN address of the host.";
                  };
                  user = lib.mkOption {
                    type = lib.types.str;
                    default = config.systemConstants.userName;
                    description = "Login user for ssh.";
                  };
                  vnc = lib.mkOption {
                    type = lib.types.nullOr lib.types.str;
                    default = null;
                    description = "Out-of-band VNC console as \"host:port\" (e.g. the Contabo panel's VNC); used by `vnc <host>`.";
                  };
                };
              }
            );
            default = import "${inputs.self}/nix/secrets/hosts.nix";
            description = "LAN inventory from nix/secrets/hosts.nix (git-crypt encrypted; the repo must be unlocked).";
          };
        };

        system = {
          type = lib.mkOption {
            type = lib.types.enum [
              "desktop"
              "laptop"
              "server"
            ];
            description = "Form factor of the host; controls laptop-specific features like touchpad and brightness keys.";
          };
          host = lib.mkOption {
            type = lib.types.str;
            description = "Canonical name of this host; used to select host-specific shell aliases and config.";
          };
        };
      };
    };
}
