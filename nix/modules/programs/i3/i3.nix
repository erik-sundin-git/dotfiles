{ inputs, ... }:
{
  flake.modules.nixos.i3 =
    { pkgs, ... }:
    {
      imports = [ inputs.self.modules.nixos.i3Lock ];

      # LightDM runs the Home Manager generated ~/.hm-xsession, which starts
      # i3 and hm-graphical-session.target (polybar, picom, ...).
      services.xserver.desktopManager.session = [
        {
          name = "home-manager";
          start = ''
            ${pkgs.runtimeShell} $HOME/.hm-xsession &
            waitPID=$!
          '';
        }
      ];
      services.displayManager.defaultSession = "home-manager";
    };

  flake.modules.homeManager.i3 =
    {
      config,
      lib,
      pkgs,
      mkWmColors,
      wmWindowRules,
      ...
    }:
    let
      t = config.theme;
      importEnv = pkgs.writeShellScript "i3-import-env" ''
        systemctl --user import-environment \
          DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
        systemctl --user restart \
          xdg-desktop-portal-gtk \
          xdg-desktop-portal
      '';
    in
    {
      imports = with inputs.self.modules.homeManager; [
        uiHelpers
        x11Base
      ];

      home.packages = [ pkgs.dmenu ];

      xsession.enable = true;
      xsession.scriptPath = ".hm-xsession";

      xsession.windowManager.i3 = {
        enable = true;

        config = {
          modifier = "Mod4";
          bars = [ ];
          workspaceAutoBackAndForth = true;
          defaultWorkspace = "workspace number 1";

          gaps = {
            inner = t.gaps;
            outer = t.gaps;
          };

          colors = mkWmColors t;

          window.border = 2;
          window.commands = map (r: {
            criteria = r.i3;
            inherit (r) command;
          }) (lib.filter (r: r ? i3) wmWindowRules);
          floating.border = 2;

          startup = [
            # The same wallpaper as sway and the greeter (black for OLED)
            {
              command =
                if config.oledTheme or false then
                  "${pkgs.xsetroot}/bin/xsetroot -solid '#000000'"
                else
                  "${pkgs.feh}/bin/feh --no-fehbg --bg-fill '${config.systemConstants.wallpaper}'";
              notification = false;
              always = true;
            }
            {
              command = "${importEnv}";
              notification = false;
            }
          ];
        };
      };
    };
}
