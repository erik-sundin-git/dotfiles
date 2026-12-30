{ inputs, ... }:
{
  den.aspects.nomad = {
    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = with inputs.self.modules.nixos; [
          inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t480s
          laptopBaseProfile
          swayfxStack
          gaming
          virtManager
          intelGen9Graphics
          lento
          zathura
          ./_hardware.nix
        ];

        systemConstants.system.host = "nomad";
        system.stateVersion = "25.11";

        chatgpt.remoteControl.enable = true;

        services.hardware.bolt.enable = true;

        gaming.battlenet = false;

        commonConfig.suspendThenHibernate = true;
        commonConfig.stayAwakeOnAc = true;

        # Intel UHD 620 (Kaby Lake-R): drivers from intelGen9Graphics, plus
        # framebuffer compression and panel self refresh for battery life
        boot.kernelParams = [
          "i915.enable_fbc=1"
          "i915.enable_psr=1"
        ];
        # throttled (from nixos-hardware) owns the power limits; thermald
        # would fight it over them
        services.thermald.enable = false;

        # Snappier on battery than TLP's default balance_power. No
        # PLATFORM_PROFILE_*: this firmware has no platform_profile.
        services.tlp.settings = {
          CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
          CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";
        };

        # Keyboard backlight on at the lowest level (1 of 2) at boot. Runs
        # after systemd-backlight, which would otherwise restore the level
        # saved at shutdown.
        systemd.services.kbd-backlight = {
          description = "Keyboard backlight on at lowest level";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-backlight@leds:tpacpi::kbd_backlight.service" ];
          serviceConfig.Type = "oneshot";
          script = ''
            echo 1 > /sys/class/leds/tpacpi::kbd_backlight/brightness
          '';
        };

        # For benchmarking throttled's power limits
        environment.systemPackages = [
          config.boot.kernelPackages.turbostat
          pkgs.stress-ng
        ];

        # Home Assistant for the home LAN only. A forwarded connection never
        # passes the INPUT firewall, so without the RETURN below 8123 would be
        # open on every network nomad joins. The home /24 comes from nomad's
        # own address in hosts.nix.
        networking.nat = {
          enable = true;
          externalInterface = "wlp61s0";
          extraCommands =
            let
              octets = lib.splitString "." config.systemConstants.network.hosts.nomad.ip;
              homeNet = lib.concatStringsSep "." (lib.take 3 octets) + ".0/24";
            in
            ''
              iptables -w -t nat -I nixos-nat-pre -i wlp61s0 ! -s ${homeNet} -p tcp --dport 8123 -j RETURN
            '';
          forwardPorts = [
            {
              destination = "${config.systemConstants.network.hosts.hass-vm.ip}:8123";
              proto = "tcp";
              sourcePort = 8123;
            }
          ];
        };

        home-manager.users.${config.systemConstants.userName} = {
          imports = with inputs.self.modules.homeManager; [
            gh
            chromium
            mail
            notmuchMailMcp
            emacsYoutube
            dellU2722d
          ];

          # Proton sync rollout, see programs/mail/mail.nix (5 = full two-way sync incl. spam)
          mailSync.stage = 5;

          notmuchMailMcp = {
            enable = true;
            allowedTags = [ "clanker" ];
          };

          # No LaTeX on nomad: texliveFull is several GB in the store
          emacs.texlive = false;

          systemConstants.thermalZonePath = "/sys/class/thermal/thermal_zone5/temp";
          selectedTheme = "stylix";
          stylixWallpaper = "planets.png";
        };
      };
  };
}
