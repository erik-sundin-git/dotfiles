{ inputs, lib, ... }:

# Stylix, enabled only by the `stylix` theme (themes/stylix.nix). It derives a
# base16 palette from the wallpaper, and the theme file maps that palette onto
# config.theme, so the existing UI modules do the theming: autoEnable is off,
# because stylix's own targets would conflict with them (sway colors and bg,
# foot/fuzzel/dunst fonts, gtk, qt, swaylock...).
#
# The wallpaper is an image (png/jpg/jpeg/webp) in nix/assets/wallpapers/stylix/:
# the one `stylixWallpaper` names (a file name there, e.g. "planets.png"), or
# the first by name when it is null. git-add a new one before rebuilding.
# Without any image the default wallpaper is used.
#
# The image is copied to its own store path (builtins.path). A path inside
# inputs.self changes with every edit to the repo, which would rerun the
# palette generator on each rebuild.
let
  wallpaperDir = ../../assets/wallpapers/stylix;
  wallpapers =
    if builtins.pathExists wallpaperDir then
      builtins.filter (n: builtins.match ".*\\.(png|jpe?g|webp)" (lib.toLower n) != null) (
        builtins.attrNames (builtins.readDir wallpaperDir)
      )
    else
      [ ];
in
{
  flake.modules.homeManager.stylix =
    { config, lib, ... }:
    let
      on = config.selectedTheme == "stylix";
      chosen = config.stylixWallpaper;
      name = if chosen != null then chosen else lib.head wallpapers;
      wallpaper =
        if chosen != null || wallpapers != [ ] then
          builtins.path {
            path = wallpaperDir + "/${name}";
            name = lib.strings.sanitizeDerivationName name;
          }
        else
          null;
    in
    {
      imports = [ inputs.stylix.homeModules.stylix ];

      options.stylixWallpaper = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "planets.png";
        description = "File name of the stylix wallpaper in nix/assets/wallpapers/stylix/; null picks the first image there.";
      };

      config = {
        assertions = [
          {
            assertion = !on || chosen == null || builtins.elem chosen wallpapers;
            message = "stylixWallpaper = \"${toString chosen}\" is not an image in nix/assets/wallpapers/stylix/ (git-add it?); found: ${lib.concatStringsSep ", " wallpapers}";
          }
        ];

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
    };
}
