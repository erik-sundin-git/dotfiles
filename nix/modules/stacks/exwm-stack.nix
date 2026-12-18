{ inputs, ... }:
{
  flake.installer.stacks.exwmStack = {
    label = "EXWM: Emacs as the window manager (X11)";
    order = 30;
    session = "x11";
  };

  flake.modules.nixos.exwmStack =
    { ... }:
    {
      imports = [ inputs.self.modules.nixos.exwm ];
      # The display manager holds the session; dunst is its notifications
      memory.earlyoomAvoid = [
        "lightdm"
        "\\.dunst-wrapped"
      ];
      home-manager.sharedModules = [
        inputs.self.modules.homeManager.exwmStack
      ];
    };

  # No waybar, fuzzel or wob (Emacs draws the bar and menus), no picom (no
  # theming yet), no borders or gaps.
  flake.modules.homeManager.exwmStack =
    { ... }:
    {
      imports = with inputs.self.modules.homeManager; [
        exwm
        xSession
        i3Lock
        gtk
        dunst
        gammastep
      ];
    };
}
