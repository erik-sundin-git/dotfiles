{ ... }:
{
  flake.modules.homeManager.nh =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      host = config.systemConstants.system.host;
      # The checkout `nh` uses (set in nh.nix)
      flakeDir = toString config.programs.nh.flake;
      buildHost = config.rebuild.buildHost;
    in
    {
      options.rebuild.buildHost = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        # Servers (wisp) don't trust erik in nix and have no builder key
        default = if config.systemConstants.system.type == "server" then null else "vps-builder";
        description = ''
          ssh host (an alias from homeManager.ssh) that `rebuild remote`
          builds on; null disables `rebuild remote` on this host.
        '';
      };

      # A script, not an alias: aliases don't exist in non-interactive shells
      # (`!` commands, Claude sessions). `rebuild [remote]
      # [switch|boot|test|build] [nh args]`: `remote` builds on
      # rebuild.buildHost (activation stays local), the next word picks the nh
      # subcommand (default switch), the rest goes to nh (e.g. --dry, which nh
      # refuses with a build host). Warns when main is behind origin.
      config.home.packages = [
        (pkgs.writeShellApplication {
          name = "rebuild";
          runtimeInputs = [
            pkgs.nh
            pkgs.git
            pkgs.coreutils
            pkgs.openssh
          ];
          text = ''
            dir=${lib.escapeShellArg flakeDir}
            remote=0
            if [[ "''${1:-}" == remote ]]; then
              remote=1
              shift
            fi
            action=switch
            case "''${1:-}" in
              switch | boot | test | build)
                action=$1
                shift
                ;;
            esac

            # Fail early rather than fall back to a
            # long local build the caller didn't ask for
            build_host_args=()
            if [[ $remote == 1 ]]; then
              ${
                if buildHost == null then
                  ''
                    echo "rebuild: remote builds are disabled on this host (rebuild.buildHost is null)" >&2
                    exit 1
                  ''
                else
                  ''
                    if ! ssh -o BatchMode=yes -o ConnectTimeout=5 ${lib.escapeShellArg buildHost} true; then
                      echo "rebuild: cannot reach ${buildHost}; run plain 'rebuild' to build locally" >&2
                      exit 1
                    fi
                    # The build host fetches from the binary caches itself
                    # instead of the laptop uploading those paths
                    build_host_args=(--build-host ${lib.escapeShellArg buildHost} --use-substitutes)
                  ''
              }
            fi

            # Offline is fine: the fetch just fails
            timeout 5 git -C "$dir" fetch --quiet 2>/dev/null || true
            if [[ "$(git -C "$dir" branch --show-current 2>/dev/null)" == main ]]; then
              behind=$(git -C "$dir" rev-list --count main..origin/main 2>/dev/null || echo 0)
              if [[ "$behind" -gt 0 ]]; then
                echo "rebuild: warning: local main is $behind commit(s) behind origin/main" >&2
              fi
            fi

            exec nh os "$action" "$dir#${host}" "''${build_host_args[@]}" "$@"
          '';
        })
      ];
    };
}
