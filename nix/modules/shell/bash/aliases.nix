{ ... }:
{
  flake.modules.homeManager.bash =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      host = config.systemConstants.system.host;
      # Same checkout `nh` uses (homeManager.nh sets it; null when nh is off)
      flakeDir =
        if config.programs.nh.flake != null then
          toString config.programs.nh.flake
        else
          "${config.home.homeDirectory}/dotfiles";
    in
    {
      # A script, not an alias: aliases don't exist in non-interactive shells
      # (`!` commands, Claude sessions). `rebuild [switch|boot|test|build]
      # [nh args]`: the first word picks the nh subcommand (default switch),
      # the rest goes to nh (e.g. --dry). Warns when main is behind origin.
      home.packages = [
        (pkgs.writeShellApplication {
          name = "rebuild";
          runtimeInputs = [
            pkgs.nh
            pkgs.git
            pkgs.coreutils
          ];
          text = ''
            dir=${lib.escapeShellArg flakeDir}
            action=switch
            case "''${1:-}" in
              switch | boot | test | build)
                action=$1
                shift
                ;;
            esac

            # Offline is fine: the fetch just fails
            timeout 5 git -C "$dir" fetch --quiet 2>/dev/null || true
            if [[ "$(git -C "$dir" branch --show-current 2>/dev/null)" == main ]]; then
              behind=$(git -C "$dir" rev-list --count main..origin/main 2>/dev/null || echo 0)
              if [[ "$behind" -gt 0 ]]; then
                echo "rebuild: warning: local main is $behind commit(s) behind origin/main" >&2
              fi
            fi

            exec nh os "$action" "$dir#${host}" "$@"
          '';
        })

        # `flake-update [nix args]`: update every flake input except lento,
        # whose private local checkout may be missing (nix would fail fetching
        # it). The names come from flake.lock, so new inputs are included.
        (pkgs.writeShellApplication {
          name = "flake-update";
          runtimeInputs = [ pkgs.jq ];
          text = ''
            cd ${lib.escapeShellArg flakeDir}
            mapfile -t inputs < <(jq -r '.nodes.root.inputs | keys[] | select(. != "lento")' flake.lock)
            exec nix flake update "''${inputs[@]}" "$@"
          '';
        })
      ];

      programs.bash.shellAliases = {
        ll = "ls -l";
        la = "ls -A";
        l = "ls -CF";

        gs = "git status";
        gc = "git commit -m";
        gp = "git push";
      };
    };
}
