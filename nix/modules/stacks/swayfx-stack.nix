{ inputs, ... }:
{
  flake.installer.stacks.swayfxStack = {
    label = "SwayFX (Wayland)";
    order = 10;
    default = true;
    session = "wayland";
  };

  flake.modules.nixos.swayfxStack =
    { ... }:
    {
      imports = with inputs.self.modules.nixos; [
        greetd
        swayfx
        swayimg
      ];

      # The foot server holds every footclient window: killing it closes them
      # all. The rest is the session itself, its bar, OSD and notifications.
      memory.earlyoomAvoid = [
        "foot"
        "sway"
        "Xwayland"
        "\\.waybar-wrapped"
        "wob"
        "\\.dunst-wrapped"
      ];

      home-manager.sharedModules = [
        inputs.self.modules.homeManager.swayfxStack
      ];
    };

  flake.modules.homeManager.swayfxStack =
    { ... }:
    {
      imports = with inputs.self.modules.homeManager; [
        swayfx
        foot
        swayLock
        waybar
        fuzzel
        gtk
        dunst
        gammastep
      ];
    };
}
