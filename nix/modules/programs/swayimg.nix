{ inputs, ... }:
{
  # Image viewer for the sway stack. The defaults go in /etc/xdg (NixOS's
  # xdg.mime), not HM's xdg.mimeApps, which would take over
  # ~/.config/mimeapps.list (see firefox.nix).
  flake.modules.nixos.swayimg =
    { lib, ... }:
    {
      xdg.mime.defaultApplications = lib.genAttrs [
        "image/avif"
        "image/bmp"
        "image/gif"
        "image/jpeg"
        "image/png"
        "image/svg+xml"
        "image/tiff"
        "image/webp"
      ] (_: "swayimg.desktop");

      home-manager.sharedModules = [ inputs.self.modules.homeManager.swayimg ];
    };

  flake.modules.homeManager.swayimg =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.swayimg ];
    };
}
