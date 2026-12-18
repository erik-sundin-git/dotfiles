{ ... }:
{
  # X11 session pieces shared by the i3 and EXWM HM modules (the Wayland
  # counterpart is homeManager.waylandBase). Needs uiHelpers (for
  # mkPolkitAgent), which both already import; importing it here too would
  # define its function-valued module args twice. Both sessions run
  # graphical-session.target for their whole lifetime (HM's xsession on i3,
  # nixos-fake-graphical-session.target on EXWM), so the services bind to it.
  flake.modules.homeManager.x11Base =
    {
      lib,
      pkgs,
      isLaptop,
      mkPolkitAgent,
      ...
    }:
    let
      # screenshot-area / screenshot-full, the same names as waylandBase's,
      # so the binds don't depend on the WM
      mkScreenshot =
        {
          name,
          args ? "",
        }:
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [
            pkgs.maim
            pkgs.xclip
          ];
          text = ''
            mkdir -p ~/Pictures/Screenshots
            f=~/Pictures/Screenshots/$(date +%Y-%m-%d_%H-%M-%S).png
            # A cancelled maim -s must not leave an empty file behind
            maim ${args} "$f" || { rm -f "$f"; exit 0; }
            xclip -selection clipboard -t image/png < "$f"
          '';
        };
    in
    {
      systemd.user.services.polkit-agent = mkPolkitAgent "graphical-session.target";

      # A user service (restarts, stops with the session) instead of a
      # startup exec; the tray icon shows in polybar or exwm-systemtray
      services.blueman-applet.enable = true;

      home.packages = [
        pkgs.xclip
        (mkScreenshot {
          name = "screenshot-area";
          args = "-s";
        })
        (mkScreenshot { name = "screenshot-full"; })
      ]
      ++ lib.optionals isLaptop [ pkgs.brightnessctl ];
    };
}
