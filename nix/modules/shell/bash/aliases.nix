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
      # A script, not an alias: aliases don't exist in non-interactive shells
      # (`!` commands, Claude sessions). `rebuild [switch|boot|test|build]
      # [nh args]`: the first word picks the nh subcommand (default switch),
      # the rest goes to nh (e.g. --dry). Warns when main is behind origin.
      home.packages = lib.optional stylixTheme stylixWallpaper ++ [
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

            ${lib.optionalString stylixTheme ''
              # The newest image in ~/Downloads becomes the wallpaper and palette
              ${lib.getExe stylixWallpaper}
            ''}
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
