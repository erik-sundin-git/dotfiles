{ inputs, lib, ... }:
{
  # zathura as the PDF reader, set up for a Bluetooth page turner (the
  # CubeTurner on nomad). Turners send Page Up/Down or the arrow keys depending
  # on their mode; all of them turn one whole page here, which suits sheet music.
  flake.modules.nixos.zathura = {
    xdg.mime.defaultApplications."application/pdf" = "org.pwmt.zathura-pdf-mupdf.desktop";

    home-manager.sharedModules = [ inputs.self.modules.homeManager.zathura ];
  };

  flake.modules.homeManager.zathura =
    { config, ... }:
    let
      c = config.theme;
      turns =
        mode:
        lib.mapAttrs' (key: action: lib.nameValuePair "${mode}${key}" action) {
          "<PageDown>" = "navigate next";
          "<PageUp>" = "navigate previous";
          "<Right>" = "navigate next";
          "<Left>" = "navigate previous";
          "<Down>" = "navigate next";
          "<Up>" = "navigate previous";
        };
    in
    {
      programs.zathura = {
        enable = true;
        options = {
          # One page at a time, fitted to the window, so a turn shows a whole page
          adjust-open = "best-fit";
          scroll-page-aware = true;
          pages-per-row = 1;

          font = "${c.fontFamily} 10";
          default-bg = c.background;
          default-fg = c.foreground;
          statusbar-bg = c.superDark;
          statusbar-fg = c.foreground;
          inputbar-bg = c.superDark;
          inputbar-fg = c.foreground;
          highlight-color = c.yellow;
          highlight-active-color = c.accent;
        };
        # Normal mode, and fullscreen (F11 / :fullscreen) for playing
        mappings = turns "" // turns "[fullscreen] ";
      };
    };
}
