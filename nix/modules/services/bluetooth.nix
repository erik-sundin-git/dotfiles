{ ... }:
{
  flake.modules.nixos.bluetooth =
    { pkgs, ... }:
    let
      sleepServices = [
        "systemd-suspend.service"
        "systemd-hibernate.service"
        "systemd-hybrid-sleep.service"
        "systemd-suspend-then-hibernate.service"
      ];
    in
    {
      # A2DP only: PulseAudio 17's native HFP backend segfaults when a headset
      # reports its battery level (parse_percentage in libbluez5-util). With
      # headset=ofono and no ofono running, no headset profiles get registered,
      # so the headset mic doesn't work over bluetooth.
      services.pulseaudio.extraConfig = ''
        load-module module-switch-on-connect
        unload-module module-bluetooth-discover
        load-module module-bluez5-discover headset=ofono enable_native_hsp_hs=false enable_native_hfp_hf=false
      '';
      services.upower.enable = true;

      hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
      };

      services.blueman.enable = true;

      # Bound in sway's options mode (mod+o b).
      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "bluetooth-toggle";
          runtimeInputs = [
            pkgs.bluez
            pkgs.libnotify
            pkgs.util-linux
          ];
          text = ''
            if bluetoothctl show | grep -q "Powered: yes"; then
              bluetoothctl power off >/dev/null
              notify-send -u low Bluetooth off
            else
              rfkill unblock bluetooth 2>/dev/null || true
              bluetoothctl power on >/dev/null
              notify-send -u low Bluetooth on
            fi
          '';
        })
      ];
      systemd.services.bluetooth-resume-reset = {
        description = "Restart bluetooth on resume to clear stale bluez objects";
        # The sleep services finish on wake-up; post-resume.target doesn't exist
        wantedBy = sleepServices;
        after = sleepServices;
        serviceConfig = {
          Type = "oneshot";
          # --no-block: don't wait on a restart from inside the resume transaction
          ExecStart = "${pkgs.systemd}/bin/systemctl --no-block try-restart bluetooth.service";
        };
      };
    };
}
