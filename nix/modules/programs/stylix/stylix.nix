{ inputs, ... }:

# Stylix, enabled only by the `stylix` theme (themes/stylix.nix). It derives a
# base16 palette from the wallpaper, and the theme file maps that palette onto
# config.theme, so the existing UI modules do the theming: autoEnable is off,
# because stylix's own targets would conflict with them (sway colors and bg,
# foot/fuzzel/dunst fonts, gtk, qt, swaylock...).
#
# The wallpaper is nix/assets/wallpapers/stylix/wallpaper.<ext>, copied from
# the newest image in ~/Downloads by `stylix-wallpaper` (run by `rebuild` on
# stylix hosts). Without one (CI, a fresh clone) the default wallpaper is used.
let
  wallpaperDir = inputs.self + "/nix/assets/wallpapers/stylix";
  wallpapers =
    if builtins.pathExists wallpaperDir then
      builtins.filter (n: builtins.match "wallpaper\\..*" n != null) (
        builtins.attrNames (builtins.readDir wallpaperDir)
      )
    else
      [ ];
  wallpaper = if wallpapers != [ ] then "${wallpaperDir}/${builtins.head wallpapers}" else null;
in
{
  flake.modules.homeManager.stylix =
    { config, lib, ... }:
    let
      on = config.selectedTheme == "stylix";
    in
    {
      imports = [ inputs.stylix.homeModules.stylix ];

      stylix = {
        enable = on;
        autoEnable = false;
        # useGlobalPkgs: HM must not set nixpkgs overlays
        overlays.enable = false;
        # gtk.nix and dconf assume a dark theme
        polarity = "dark";
        image = config.systemConstants.wallpaper;
      };

      # sway, i3 and the LightDM greeter read this; oledTheme still overrides it
      systemConstants.wallpaper = lib.mkIf (on && wallpaper != null) wallpaper;
    };
}
