{ ... }:
{
  flake.modules.nixos.xfce =
    { ... }:
    {
      services.xserver.desktopManager.xfce.enable = true;
    };

  flake.modules.homeManager.xfce =
    { config, ... }:
    {
      # xfsettingsd pushes XSETTINGS that override gtk's settings.ini.
      xfconf.settings.xsettings = {
        "Net/ThemeName" = config.gtk.theme.name;
        "Net/IconThemeName" = config.gtk.iconTheme.name;
      };
    };
}
