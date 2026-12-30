{ ... }:
{
  # `rebuild-prompt` (mod+Shift+r): opens a floating terminal that builds this
  # host with live progress, then shows the package diff and asks for the sudo
  # password. It activates exactly what was built, even if the checkout has
  # changed since. Nothing is activated without the password; closing the
  # terminal cancels the build.
  flake.modules.homeManager.swayfx =
    { pkgs, ... }:
    {
      home.packages = [
        (pkgs.writeShellApplication {
          name = "rebuild-prompt";
          # foot, sudo and rebuild (homeManager.nh) come from PATH
          runtimeInputs = [
            pkgs.coreutils
            pkgs.libnotify
            pkgs.nh
            pkgs.util-linux
          ];
          text = ''
            state="''${XDG_STATE_HOME:-$HOME/.local/state}/rebuild-prompt"

            if [[ "''${1:-}" != --run ]]; then
              mkdir -p "$state"
              # Inherited by the terminal, so held until it is closed
              exec {lock}>"$state/lock"
              if ! flock -n "$lock"; then
                notify-send -u low Rebuild "Already running"
                exit 0
              fi
              exec foot --app-id rebuild-prompt "$0" --run
            fi

            # In the terminal. The out link also keeps the build from being
            # garbage collected
            until rebuild build --out-link "$state/result"; do
              notify-send -u critical Rebuild "Build failed"
              read -rp "Build failed. Enter to try again, Ctrl+C to close. "
            done

            system=$(readlink -f "$state/result")
            if [[ "$system" == "$(readlink -f /run/current-system)" &&
              "$system" == "$(readlink -f /nix/var/nix/profiles/system)" ]]; then
              notify-send -u low Rebuild "Already up to date"
              exit 0
            fi

            notify-send Rebuild "Built. Enter your password to activate."
            # Again after a failure (sudo gives up when the prompt is left
            # alone for a few minutes)
            until nh os switch "$system"; do
              read -rp "Not activated. Enter to try again, Ctrl+C to close. "
            done
            notify-send -u low Rebuild "New configuration is active"
          '';
        })
      ];

      wayland.windowManager.sway.extraConfig = ''
        for_window [app_id="rebuild-prompt"] floating enable, resize set 1000 720, move position center
      '';
    };
}
