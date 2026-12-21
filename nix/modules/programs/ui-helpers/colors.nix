{ ... }:
{
  flake.modules.homeManager.uiHelpers =
    { lib, ... }:
    let
      mkColors =
        {
          border,
          background ? border,
          text,
          indicator ? border,
          childBorder ? border,
        }:
        {
          inherit
            border
            background
            text
            indicator
            childBorder
            ;
        };
    in
    {
      # Title bar colors for i3 and sway (same option schema in both)
      _module.args.mkWmColors = c: {
        focused = mkColors {
          border = c.accent;
          text = c.background;
          indicator = c.cyan;
        };
        focusedInactive = mkColors {
          border = c.black;
          text = c.foreground;
        };
        unfocused = mkColors {
          border = c.black;
          background = c.background;
          text = c.brightBlack;
        };
        urgent = mkColors {
          border = c.red;
          text = c.urgentForeground;
        };
      };

      # GTK CSS doesn't accept alpha(#hex, a), so waybar's CSS uses this
      _module.args.hexToRgba =
        hex: alpha:
        let
          fromHex = lib.fromHexString;
          h = lib.removePrefix "#" hex;
        in
        "rgba(${toString (fromHex (lib.substring 0 2 h))}, ${toString (fromHex (lib.substring 2 2 h))}, ${
          toString (fromHex (lib.substring 4 2 h))
        }, ${alpha})";
    };
}
