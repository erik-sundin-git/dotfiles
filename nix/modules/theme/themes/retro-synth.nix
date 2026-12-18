{ ... }:

# Retro synth — original synthwave / 80s neon palette (no upstream).
# Deep purple-navy base with hot pink, cyan and sunset-orange neon accents;
# black is a lifted violet surface so tabs and header bars read as raised.
{
  flake.modules.generic.theme =
    { lib, config, ... }:
    {
      config.theme = lib.mkIf (config.selectedTheme == "retro-synth") {
        # Accent: hot pink — the signature neon, and it stands clear of the
        # purple-navy background and the blue/cyan terminal colors.
        accent = "#ff5fd2";

        # Shape/opacity: rounded, translucent with blur, roomy gaps (neon glass).
        rounding = 8;
        gaps = 6;
        opacity = 0.93;
        blur = true;

        background = "#1b1530"; # night
        superDark = "#120e22"; # deep night
        foreground = "#f2e9ff"; # haze white
        cursor = "#36e2f2"; # neon cyan
        cursorText = "#1b1530"; # night

        black = "#2f2650"; # violet surface
        red = "#ff4f79"; # laser red
        green = "#4af2a1"; # grid green
        yellow = "#ffb347"; # sunset orange
        blue = "#5aa9ff"; # chrome blue
        magenta = "#ff5fd2"; # hot pink
        cyan = "#36e2f2"; # neon cyan
        white = "#c9bde6"; # dim haze

        brightBlack = "#6e5f99"; # muted violet (comments)
        brightRed = "#ff7a9c";
        brightGreen = "#7dffc0";
        brightYellow = "#ffd27a";
        brightBlue = "#8cc4ff";
        brightMagenta = "#ff8fe0";
        brightCyan = "#7af0fa";
        brightWhite = "#ffffff";
      };
    };
}
