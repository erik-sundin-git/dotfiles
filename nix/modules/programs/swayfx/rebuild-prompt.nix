{ ... }:
{
  # `rebuild-prompt` (mod+Shift+r): builds this host in the background, then
  # opens a floating terminal that shows the package diff and asks for the sudo
  # password. It activates exactly what was built, even if the checkout has
  # changed since. Nothing is activated without the password.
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
            # In the terminal: activate SYSTEM, again after a failure (sudo
            # gives up when the prompt is left alone for a few minutes)
            if [[ "''${1:-}" == --activate ]]; then
              until nh os switch "$2"; do
                read -rp "Not activated. Enter to try again, Ctrl+C to close. "
              done
              notify-send -u low Rebuild "New configuration is active"
              exit 0
            fi

            state="''${XDG_STATE_HOME:-$HOME/.local/state}/rebuild-prompt"
            mkdir -p "$state"
            # Held until the terminal is closed
            exec {lock}>"$state/lock"
            if ! flock -n "$lock"; then
              notify-send -u low Rebuild "Already running"
              exit 0
            fi

            notify-send -u low Rebuild "Building..."
            # The out link also keeps the build from being garbage collected
            if ! rebuild build --no-rom --out-link "$state/result" >"$state/log" 2>&1 </dev/null; then
              notify-send -u critical Rebuild "Build failed"
              exec foot --app-id rebuild-prompt less -R +G "$state/log"
            fi

            system=$(readlink -f "$state/result")
            if [[ "$system" == "$(readlink -f /run/current-system)" &&
              "$system" == "$(readlink -f /nix/var/nix/profiles/system)" ]]; then
              notify-send -u low Rebuild "Already up to date"
              exit 0
            fi

            notify-send Rebuild "Built. Enter your password to activate."
            exec foot --app-id rebuild-prompt "$0" --activate "$system"
          '';
        })
      ];

      wayland.windowManager.sway.extraConfig = ''
        for_window [app_id="rebuild-prompt"] floating enable, resize set 1000 720, move position center
      '';
    };
}
