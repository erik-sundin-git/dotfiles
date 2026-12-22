{ ... }:
let
  # Idle sleep, shared by swayidle and xautolock. commonConfig (NixOS side)
  # decides suspend vs suspend-then-hibernate and whether to stay awake on AC.
  idleSleep =
    { pkgs, osConfig }:
    let
      sleep =
        if osConfig.commonConfig.suspendThenHibernate or false then "suspend-then-hibernate" else "suspend";
      # Bash builtins only: swayidle's and xautolock's PATH has no coreutils
      onAc = pkgs.writeShellScript "on-ac" ''
        for supply in /sys/class/power_supply/*; do
          [ -r "$supply/type" ] && [ -r "$supply/online" ] || continue
          [ "$(< "$supply/type")" = Mains ] && [ "$(< "$supply/online")" = 1 ] && exit 0
        done
        exit 1
      '';
    in
    {
      sleepCommand = "${pkgs.systemd}/bin/systemctl ${sleep}";
      # With commonConfig.stayAwakeOnAc, skip the command while on AC
      acGuard =
        command:
        if osConfig.commonConfig.stayAwakeOnAc or false then
          "if ${onAc}; then exit 0; else exec ${command}; fi"
        else
          command;
    };
in
{
  # Sway / Wayland: swaylock + swayidle. Locking is triggered by
  # `loginctl lock-session` (bound to mod+Ctrl+l in swayBindingsData), which
  # systemd-logind forwards over D-Bus; swayidle catches it and runs swaylock.
  flake.modules.homeManager.swayLock =
    {
      config,
      pkgs,
      lib,
      isLaptop,
      osConfig ? { },
      ...
    }:
    let
      inherit (idleSleep { inherit pkgs osConfig; }) sleepCommand acGuard;
      c = config.theme;
      hex = lib.removePrefix "#";
      swaylock = lib.getExe config.programs.swaylock.package;
      swaymsg = "${config.wayland.windowManager.sway.package}/bin/swaymsg";
    in
    {
      programs.swaylock = {
        enable = true;
        package = pkgs.swaylock-effects;
        settings = {
          color = hex c.background;
          font-size = 24;
          indicator-radius = 100;
          indicator-thickness = 8;
          ring-color = hex c.accent;
          key-hl-color = hex c.green;
          bs-hl-color = hex c.red;
          inside-color = hex c.background;
          text-color = hex c.foreground;
          separator-color = "00000000";
          fade-in = "0.2";
          ignore-empty-password = true;
          show-failed-attempts = true;
        };
      };

      services.swayidle = {
        enable = true;
        events = {
          before-sleep = "${swaylock} -f";
          lock = "${swaylock} -f";
          # Outputs powered off by the timeout below must come back on resume
          after-resume = "${swaymsg} 'output * power on'";
        };
        timeouts = [
          # With stayAwakeOnAc, nothing below fires on AC: no lock, blank or sleep
          {
            timeout = 1200;
            command = acGuard "${swaylock} -f";
          }
          # Blank the screens a minute after locking (desktops never suspend)
          {
            timeout = 1260;
            command = acGuard "${swaymsg} 'output * power off'";
            resumeCommand = "${swaymsg} 'output * power on'";
          }
        ]
        ++ lib.optional isLaptop {
          timeout = 1800;
          command = acGuard sleepCommand;
        };
      };
    };

  # i3lock-color authenticates through PAM. Imported by nixos.i3 and
  # nixos.exwm, whose stacks add homeManager.i3Lock.
  flake.modules.nixos.i3Lock = {
    security.pam.services.i3lock = { };
  };

  # i3 / X11: services.screen-locker wraps xss-lock + i3lock, so
  # loginctl lock-session locks; xautolock adds inactivity timeout.
  flake.modules.homeManager.i3Lock =
    {
      config,
      pkgs,
      lib,
      isLaptop,
      osConfig ? { },
      ...
    }:
    let
      inherit (idleSleep { inherit pkgs osConfig; }) sleepCommand acGuard;
      c = config.theme;
      hex = lib.removePrefix "#";
      lockCmd = "${pkgs.i3lock-color}/bin/i3lock-color --color=${hex c.background} --clock --inside-color=${hex c.background}ff --ring-color=${hex c.accent}ff --keyhl-color=${hex c.green}ff --bshl-color=${hex c.red}ff --time-color=${hex c.foreground}ff --date-color=${hex c.foreground}ff --nofork";
    in
    {
      home.packages = [ pkgs.i3lock-color ];

      services.screen-locker = {
        enable = true;
        lockCmd = lockCmd;
        inactiveInterval = 20;
        xautolock.enable = isLaptop;
        # Sleep after 30 min idle on laptops, like swayidle: locked at 20 min,
        # xautolock's killer runs 10 min later (i3 and EXWM)
        xautolock.extraOptions = lib.mkIf isLaptop [
          "-killtime 10"
          "-killer '${acGuard sleepCommand}'"
        ];
      };
    };
}
