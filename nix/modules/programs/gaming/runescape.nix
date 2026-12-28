{ ... }:
{
  # RuneScape on gaming hosts: Bolt (the launcher, which runs RuneLite), a
  # dunst rule that focuses RuneLite on its notifications, and an OSRS entry.
  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # Default on (every gaming host): 1.5G (plus a JDK 17) for RuneScape. Also
      # gates the RuneLite focus rule and the OSRS entry below.
      options.gaming.boltLauncher = lib.mkEnableOption "Bolt, the RuneScape launcher" // {
        default = true;
      };

      config = lib.mkIf config.gaming.boltLauncher {
        environment.systemPackages = [ pkgs.bolt-launcher ];

        home-manager.sharedModules = [
          # A RuneLite notification (idle, low HP, ...) focuses the game's
          # window, which switches to its workspace. Sway only; dunst runs
          # the script for each notification whose appname matches.
          (
            { config, ... }:
            let
              sway = config.wayland.windowManager.sway;
            in
            {
              services.dunst.settings.runelite = lib.mkIf sway.enable {
                appname = "RuneLite";
                script = toString (
                  pkgs.writeShellScript "runelite-focus" ''
                    exec ${sway.package}/bin/swaymsg -q '[class="net-runelite-client-RuneLite"] focus'
                  ''
                );
              };
            }
          )
          # An "Old School RuneScape" launcher entry (fuzzel, mod+d). Bolt has
          # no CLI to start a game, so it opens Bolt; OSRS is started from there.
          # genericName "OSRS" so typing osrs matches (fuzzel searches it).
          {
            xdg.desktopEntries.osrs = {
              name = "Old School RuneScape";
              genericName = "OSRS";
              exec = "bolt-launcher";
              # The official OSRS site's favicon (its largest size)
              icon = "${pkgs.fetchurl {
                url = "https://www.runescape.com/img/rsp777/os-favicon-196x196.png";
                hash = "sha256-DktiNv0dAg7dtUI4h4+j2iO+Ufxuut0a+SyFb1kltsI=";
              }}";
              categories = [ "Game" ];
              settings.Keywords = "osrs;runescape;runelite;bolt;";
            };
          }
        ];
      };
    };
}
