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
      stylixTheme = config.selectedTheme == "stylix";
      buildHost = config.rebuild.buildHost;

      # `stylix-wallpaper`: copy the newest jpg/png in ~/Downloads to the
      # stylix wallpaper asset (programs/stylix/stylix.nix) and git-add it, so
      # the pure flake sees it. The extension filter skips other files and
      # unfinished downloads. A no-op when that image is already the wallpaper.
      stylixWallpaper = pkgs.writeShellApplication {
        name = "stylix-wallpaper";
        runtimeInputs = [
          pkgs.findutils
          pkgs.coreutils
          pkgs.diffutils
          pkgs.git
        ];
        text = ''
          dir=${lib.escapeShellArg flakeDir}/nix/assets/wallpapers/stylix
          src=$(find "$HOME/Downloads" -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) \
            -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -n1 | cut -f2-)
          if [[ -z "$src" ]]; then
            echo "stylix-wallpaper: no jpg/png in ~/Downloads, keeping the current wallpaper" >&2
            exit 0
          fi

          mkdir -p "$dir"
          ext=''${src##*.}
          ext=''${ext,,}
          [[ $ext == jpeg ]] && ext=jpg
          new="$dir/wallpaper.$ext"
          if [[ -f "$new" ]] && cmp -s "$src" "$new"; then
            exit 0
          fi

          git -C "$dir" rm -q --cached --ignore-unmatch -- 'wallpaper.*' >/dev/null
          rm -f "$dir"/wallpaper.*
          cp -- "$src" "$new"
          git -C "$dir" add -- "$new"
          echo "stylix-wallpaper: $(basename "$src") -> $new (staged, commit to keep it)"
        '';
      };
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
      config.home.packages = lib.optional stylixTheme stylixWallpaper ++ [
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

            # Fail early (before stylix-wallpaper) rather than fall back to a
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

            ${lib.optionalString stylixTheme ''
              # The newest image in ~/Downloads becomes the wallpaper and palette
              ${lib.getExe stylixWallpaper}
            ''}
            exec nh os "$action" "$dir#${host}" "''${build_host_args[@]}" "$@"
          '';
        })

        # `flake-update [nix args]`: update every flake input from anywhere
        (pkgs.writeShellApplication {
          name = "flake-update";
          text = ''
            cd ${lib.escapeShellArg flakeDir}
            exec nix flake update "$@"
          '';
        })
      ];

      config.programs.bash.shellAliases = {
        ll = "ls -l";
        la = "ls -A";
        l = "ls -CF";

        gs = "git status";
        gc = "git commit -m";
        gp = "git push";
      };
    };
}
