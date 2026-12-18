{ ... }:

# Retro PC — original palette in the style of a DOS-era VGA text-mode screen
# (no upstream). Navy background, light-gray text, the saturated 16-color
# hues lifted enough to read on the blue; black is a raised blue surface so
# tabs and header bars stand out, and the block cursor is yellow.
{
  flake.modules.generic.theme =
    { lib, config, ... }:
    {
      config.theme = lib.mkIf (config.selectedTheme == "retro-pc") {
        # Accent: cyan — the menu-bar highlight of text-mode tools; navy text on
        # it reads well, and it stands clear of the blue background.
        accent = "#55ffff";

        # Shape/opacity: square, opaque and flush, like a text-mode screen.
        rounding = 0;
        gaps = 0;
        opacity = 1.0;
        blur = false;

        background = "#000080"; # navy
        superDark = "#000058"; # deep navy
        foreground = "#c0c0c0"; # light gray
        cursor = "#ffff55"; # yellow
        cursorText = "#000080"; # navy

        black = "#2020a8"; # raised blue surface
        red = "#ff5555";
        green = "#55ff55";
        yellow = "#ffff55";
        blue = "#7f9fff"; # lifted off the background
        magenta = "#ff55ff";
        cyan = "#55ffff";
        white = "#a8a8a8"; # dim gray

        brightBlack = "#8080c0"; # muted blue-gray (comments)
        brightRed = "#ff8a8a";
        brightGreen = "#8aff8a";
        brightYellow = "#ffffa0";
        brightBlue = "#a8c0ff";
        brightMagenta = "#ff8aff";
        brightCyan = "#a0ffff";
        brightWhite = "#ffffff";
      };
    };
}
