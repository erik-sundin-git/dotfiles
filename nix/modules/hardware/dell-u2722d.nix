{ ... }:
{
  # The desk monitor (Dell U2722D) at 1440p, with the laptop panel to its
  # left. Both laptops' panels are 1920 px wide in sway's logical layout
  # (nomad 1080p at scale 1, xps 4K at scale 2). Imported by the laptops that
  # dock to it (nomad, xps).
  flake.modules.homeManager.dellU2722d =
    { config, ... }:
    {
      wayland.windowManager.sway.config.output = {
        "Dell Inc. DELL U2722D 3JYTCH3" = {
          mode = "2560x1440";
          position = "1920,0";
          # Always the wallpaper, even with oledTheme (which blacks out "*"):
          # the Dell is an IPS panel, so black saves nothing there.
          bg = "'${config.systemConstants.wallpaper}' fill";
        };
        "eDP-1".position = "0,0";
      };
    };
}
