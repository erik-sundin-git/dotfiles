{ ... }:

# Generated from the wallpaper by stylix (programs/stylix/stylix.nix, which
# enables stylix when this theme is selected). base00-07 run dark to light,
# base08-0F are the accents; base16 has no separate bright accents.
{
  flake.modules.generic.theme =
    { lib, config, ... }:
    {
      config.theme = lib.mkIf (config.selectedTheme == "stylix") (
        let
          b = config.lib.stylix.colors.withHashtag;
        in
        {
          rounding = 6;
          gaps = 4;
          # Translucent terminals and Emacs (background only, text stays
          # solid), blurred so the wallpaper shows through softly
          opacity = 0.9;
          blur = true;

          background = b.base00;
          superDark = b.base00;
          foreground = b.base05;
          cursor = b.base05;
          cursorText = b.base00;

          black = b.base01;
          red = b.base08;
          green = b.base0B;
          yellow = b.base0A;
          blue = b.base0D;
          magenta = b.base0E;
          cyan = b.base0C;
          white = b.base04;

          brightBlack = b.base03;
          brightRed = b.base08;
          brightGreen = b.base0B;
          brightYellow = b.base0A;
          brightBlue = b.base0D;
          brightMagenta = b.base0E;
          brightCyan = b.base0C;
          brightWhite = b.base07;
        }
      );
    };
}
