{ ... }:
{
  flake.modules.nixos.waylandBase =
    { pkgs, ... }:
    {
      environment.sessionVariables = {
        NIXOS_OZONE_WL = "1";
        QT_QPA_PLATFORM = "wayland;xcb";
      };

      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      };
    };

  # Wayland pieces for the sway HM module (the X11 counterpart is
  # homeManager.x11Base).
  flake.modules.homeManager.waylandBase =
    {
      config,
      lib,
      pkgs,
      isLaptop,
      ...
    }:
    let
      # screenshot-area / screenshot-full, the same names as x11Base's, so
      # the binds don't depend on the WM
      mkGrim =
        { name, area }:
        pkgs.writeShellApplication {
          inherit name;
          # swaymsg comes from PATH: the session's (HM-wrapped) sway
          runtimeInputs = [
            pkgs.grim
            pkgs.wl-clipboard
            pkgs.jq
            pkgs.libnotify
          ]
          ++ lib.optional area pkgs.slurp;
          text = ''
            mkdir -p ~/Pictures/Screenshots
            f=~/Pictures/Screenshots/$(date +%Y-%m-%d_%H-%M-%S).png
            ${
              if area then
                ''
                  # Cancelling slurp exits non-zero; bail before touching $f
                  geom=$(slurp) || exit 0
                  grim -g "$geom" "$f"
                ''
              else
                ''
                  # Only the focused monitor, not every output side by side
                  out=$(swaymsg -t get_outputs 2>/dev/null | jq -r '.[] | select(.focused).name' || true)
                  grim ''${out:+-o "$out"} "$f"
                ''
            }
            wl-copy --type image/png < "$f"
            notify-send -u low -a screenshot "Screenshot saved" "$f" || true
          '';
        };
    in
    {
      programs.emacs.package = pkgs.emacs-pgtk;
      # Start the daemon after the compositor so it inherits WAYLAND_DISPLAY;
      # child processes it spawns (e.g. mpv from ~/dev/emacs-yt) need it.
      # "graphical" alone binds it to graphical-session.target, which comes
      # up before sway exports its environment (see CLAUDE.md), so bind it to
      # the compositor's own target.
      services.emacs.startWithUserSession = "graphical";
      systemd.user.services.emacs = {
        Unit.After = lib.mkForce [ config.wayland.systemd.target ];
        Unit.PartOf = lib.mkForce [ config.wayland.systemd.target ];
        Install.WantedBy = lib.mkForce [ config.wayland.systemd.target ];
      };

      home.packages = [
        pkgs.jq
        pkgs.grim
        pkgs.slurp
        pkgs.wl-clipboard
        pkgs.swaybg
      ]
      ++ [
        (mkGrim {
          name = "screenshot-area";
          area = true;
        })
        (mkGrim {
          name = "screenshot-full";
          area = false;
        })
      ]
      ++ lib.optionals isLaptop [ pkgs.brightnessctl ];
    };
}
