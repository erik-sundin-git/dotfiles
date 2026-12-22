{ ... }:

# Generated from the wallpaper by stylix (theme/stylix.nix, which
# enables stylix when this theme is selected). base00-07 run dark to light,
# base08-0F are the accents; base16 has no separate bright accents.
{
  flake.modules.generic.theme =
    { lib, config, ... }:
    {
      config.theme = lib.mkIf (config.selectedTheme == "stylix") (
        let
          b = config.lib.stylix.colors.withHashtag;
          # Fixed status colors: a one-hue wallpaper (planets.png is all blue)
          # turns base08/0A/0B into near-copies of blue, so warnings vanish.
          # Soft, cool-leaning tones that sit on a dark navy background.
          red = "#e8828f"; # muted rose
          yellow = "#e6c98f"; # pale sand-gold
          green = "#86d4b4"; # seafoam
        in
        {
          rounding = 0;
          gaps = 0;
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
          inherit red green yellow;
          blue = b.base0D;
          magenta = b.base0E;
          cyan = b.base0C;
          white = b.base04;

          brightBlack = b.base03;
          brightRed = red;
          brightGreen = green;
          brightYellow = yellow;
          brightBlue = b.base0D;
          brightMagenta = b.base0E;
          brightCyan = b.base0C;
          brightWhite = b.base07;
        }
      );
    };
}
