{ ... }:
{
  # X11-only session setup, imported by the X stacks (i3, EXWM, XFCE).
  # LightDM sources ~/.xprofile at login.
  flake.modules.homeManager.xSession =
    {
      config,
      lib,
      isLaptop,
      ...
    }:
    let
      kb = config.systemConstants.keyboard;
    in
    {
      home.file.".xprofile".text = ''
        setxkbmap ${kb.layout} -option ${kb.options}
        ${lib.optionalString isLaptop "xinput set-prop \"Elan Touchpad\" \"libinput Tapping Enabled\" 1"}

        # per-device pointer acceleration
        for id in $(xinput list --id-only); do
          if xinput list-props "$id" 2>/dev/null | grep -q "libinput Accel Speed "; then
            xinput set-prop "$id" "libinput Accel Speed" 0.5
          fi
        done
        xrdb -merge ~/.Xresources
      '';

      # xresources, not home.file: home.pointerCursor (gtk.nix) adds its own
      # Xcursor properties to the same file. EXWM forces its own Xft.dpi.
      xresources.properties = lib.mkIf isLaptop { "Xft.dpi" = 144; };
    };
}
