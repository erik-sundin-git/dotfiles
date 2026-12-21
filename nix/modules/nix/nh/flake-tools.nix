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
      # Read by waybar's custom/updates module (programs/waybar.nix)
      waybarCache = "${config.xdg.cacheHome}/updates/waybar.json";

      # `updates [--waybar]`: which installed packages would change version
      # if every flake input were updated. Evaluates this host against the
      # latest inputs without writing flake.lock (nothing is built) and
      # compares the result with the running system's packages. --waybar
      # prints waybar JSON (icon + count, the list as tooltip) instead.
      updates = pkgs.writeShellApplication {
        name = "updates";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.jq
          pkgs.util-linux
        ];
        text = ''
          waybar=0
          [[ "''${1:-}" == --waybar ]] && waybar=1

          tmp=$(mktemp -d)
          trap 'rm -rf "$tmp"' EXIT

          [[ $waybar == 1 ]] || echo "updates: evaluating ${host} against the latest inputs..." >&2
          drv=$(nix eval --raw --recreate-lock-file --no-write-lock-file \
            ${lib.escapeShellArg flakeDir}"#nixosConfigurations.${host}.config.system.build.toplevel.drvPath" \
            2>"$tmp/eval.log") || {
            cat "$tmp/eval.log" >&2
            exit 1
          }

          nix-store -qR /run/current-system >"$tmp/old"
          nix-store -qR "$drv" | grep '\.drv$' >"$tmp/new"

          # pname/version split like builtins.parseDrvName; a trailing
          # output name (-man, -lib, ...) is dropped. A package counts when
          # a version it runs now is gone from the new closure.
          awk '
            function parse(path,   n, p, base, i) {
              n = split(path, p, "/"); base = substr(p[n], 34); sub(/\.drv$/, "", base)
              for (i = 1; i < length(base); i++)
                if (substr(base, i, 1) == "-" && substr(base, i + 1, 1) !~ /[A-Za-z]/) {
                  pname = substr(base, 1, i - 1); ver = substr(base, i + 1)
                  sub(/-[A-Za-z][A-Za-z0-9]*$/, "", ver)
                  return pname !~ /^nixos-system-/ && ver !~ /\.(tar|zip|patch|xpi)|source/
                }
              return 0
            }
            FNR == NR { if (parse($0)) { old[pname, ver] = 1; names[pname] = 1 }; next }
            parse($0) && (pname in names) { new[pname, ver] = 1; seen[pname] = 1 }
            END {
              for (k in old) {
                split(k, kv, SUBSEP)
                if (!(kv[1] in seen) || (k in new) || (kv[1] in done)) continue
                done[kv[1]] = 1; to = ""
                for (j in new) {
                  split(j, nv, SUBSEP)
                  if (nv[1] == kv[1] && !((kv[1], nv[2]) in old)) to = to (to ? ", " : "") nv[2]
                }
                if (to != "") print kv[1] "\t" kv[2] " -> " to
              }
            }' "$tmp/old" "$tmp/new" | sort >"$tmp/list"

          count=$(wc -l <"$tmp/list")
          if [[ $waybar == 1 ]]; then
            # Package icon + count; dimmed at 0 so the module stays visible
            jq -cn --argjson count "$count" --arg list "$(column -t -s $'\t' "$tmp/list")" \
              --arg checked "$(date +%H:%M)" '{
                text: "󰏗 \($count)",
                tooltip: (if $count == 0 then "No updates available"
                          else "\($count) package(s) can be updated\n\n\($list)" end
                          + "\n\nChecked \($checked)"),
                class: (if $count == 0 then "none" else "available" end)
              }'
          elif [[ $count -eq 0 ]]; then
            echo "No updates available."
          else
            column -t -s $'\t' "$tmp/list"
            echo
            echo "$count package(s) can be updated."
          fi
        '';
      };
    in
    {
      # Hourly, plus 5 min after login; a failed run (offline) keeps the last
      # result. Written via a temp file so waybar never reads half of it.
      systemd.user.services.updates-check = {
        Unit.Description = "Count available package updates for waybar";
        Service = {
          Type = "oneshot";
          Nice = 19;
          # The system's nix (same version as nixos-rebuild uses)
          Environment = "PATH=/run/current-system/sw/bin";
          ExecStart = toString (
            pkgs.writeShellScript "updates-check" ''
              set -euo pipefail
              mkdir -p "$(dirname ${waybarCache})"
              ${lib.getExe updates} --waybar >${waybarCache}.tmp
              mv ${waybarCache}.tmp ${waybarCache}
            ''
          );
        };
      };
      systemd.user.timers.updates-check = {
        Unit.Description = "Count available package updates hourly";
        Timer = {
          OnStartupSec = "5min";
          OnUnitActiveSec = "1h";
        };
        Install.WantedBy = [ "timers.target" ];
      };

      home.packages = [
        updates

        # `flake-update [nix args]`: update every flake input from anywhere
        (pkgs.writeShellApplication {
          name = "flake-update";
          text = ''
            cd ${lib.escapeShellArg flakeDir}
            exec nix flake update "$@"
          '';
        })
      ];
    };
}
