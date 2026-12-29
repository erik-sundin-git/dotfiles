{ ... }:
{
  flake.modules.homeManager.waybar =
    {
      config,
      lib,
      pkgs,
      hexToRgba,
      isLaptop,
      osConfig ? { },
      ...
    }:
    let
      c = config.theme;
      thermalPath = config.systemConstants.thermalZonePath;
      # claude-code comes from HM on the profiles (homeManager.claudeCode) and
      # is installed system-wide on the live ISO
      hasClaude =
        config.programs.claude-code.enable
        || lib.any (p: lib.getName p == "claude-code") (osConfig.environment.systemPackages or [ ]);
      # Installed system-wide by the profiles; not on the live ISO
      hasCodex = lib.any (p: lib.getName p == "codex") (osConfig.environment.systemPackages or [ ]);
      # One module for both; a click shows the other one
      usageProviders = lib.optional hasClaude "claude" ++ lib.optional hasCodex "codex";
      hasUsage = usageProviders != [ ];
      usageSignal = 8;
      # Prints the selected provider's usage; `next` selects the following one
      # and has waybar rerun the module. Readings are reused for a few minutes,
      # so clicking (and a second bar) doesn't hit the rate-limited endpoint.
      aiUsage = pkgs.writeShellApplication {
        name = "waybar-ai-usage";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.systemd
        ]
        ++ lib.optional hasClaude pkgs.local.claude-usage
        ++ lib.optional hasCodex pkgs.local.codex-usage;
        text = ''
          providers=(${toString usageProviders})
          cache="''${XDG_CACHE_HOME:-$HOME/.cache}"
          state="''${XDG_STATE_HOME:-$HOME/.local/state}/waybar-ai-usage"
          selected=$(cat "$state" 2>/dev/null || true)
          index=0
          for i in "''${!providers[@]}"; do
            [ "''${providers[i]}" != "$selected" ] || index=$i
          done

          if [ "''${1:-}" = next ]; then
            mkdir -p "''${state%/*}"
            echo "''${providers[(index + 1) % ''${#providers[@]}]}" > "$state"
            # Not pkill: its pattern would match this script too
            exec systemctl --user kill --kill-whom=main --signal=RTMIN+${toString usageSignal} waybar.service
          fi

          usage() { # $1 = provider
            local last="$cache/$1-usage/last.json" age
            if [ -s "$last" ]; then
              age=$(($(date +%s) - $(stat -c %Y "$last")))
              if [ "$age" -lt 240 ]; then
                cat "$last"
                return
              fi
            fi
            "waybar-$1-usage"
          }

          # A provider that isn't logged in prints nothing: show the other one
          for ((i = 0; i < ''${#providers[@]}; i++)); do
            out=$(usage "''${providers[(index + i) % ''${#providers[@]}]}") || out=""
            if [ -n "$out" ]; then
              printf '%s\n' "$out"
              break
            fi
          done
        '';
      };
      # The hourly updates-check timer (homeManager.nh) writes this; the
      # live ISO has no nh, so no module there
      hasUpdates = config.systemd.user.services ? updates-check;
      updatesCache = "${config.xdg.cacheHome}/updates/waybar.json";
      oledOutputs = config.waybarOledOutputs;

      bar = {
        position = "bottom";
        height = 24;
        spacing = 4;

        modules-left = [
          "sway/workspaces"
          "sway/mode"
          "tray"
        ];
        modules-right = [
          "idle_inhibitor"
          "mpris"
          "network"
        ]
        ++ lib.optionals isLaptop [ "battery" ]
        ++ [
          "disk"
          "memory"
        ]
        ++ lib.optionals hasUpdates [ "custom/updates" ]
        ++ lib.optionals hasUsage [ "custom/ai-usage" ]
        ++ [
          "clock"
        ]
        ++ lib.optionals (thermalPath != null) [ "temperature" ];

        # Keeps swayidle from locking/blanking (e.g. while watching mpv)
        idle_inhibitor = {
          format = "{icon}";
          format-icons = {
            activated = "";
            deactivated = "";
          };
        };

        # What mpv (yt) plays; hidden when nothing does.
        mpris = {
          format = "{status_icon} {title}";
          format-paused = "{status_icon} {title}";
          status-icons = {
            playing = "▶";
            paused = "⏸";
          };
          max-length = 40;
          ignored-players = [
            "firefox"
            "chromium"
          ];
        };

        tray = {
          icon-size = 14;
          spacing = 4;
        };

        "sway/workspaces" = {
          format = "{name}";
        };

        "sway/mode" = {
          format = "{}";
        };

        network = {
          format-wifi = "W: {essid}";
          format-ethernet = "E: {ipaddr}";
          format-disconnected = "down";
          interval = 15;
        };

        battery = {
          adapter = "AC";
          format = "{icon} {capacity}%";
          format-charging = "󱐋 {capacity}%";
          format-full = "{icon} full";
          format-icons = [
            "󰂎"
            "󰁺"
            "󰁻"
            "󰁼"
            "󰁽"
            "󰁾"
            "󰁿"
            "󰂀"
            "󰂁"
            "󰂂"
            "󰁹"
          ];
          full-at = 98;
          states = {
            low = 30;
            critical = 10;
          };
          interval = 30;
        };

        disk = {
          format = " {free}";
          interval = 60;
        };

        memory = {
          format = " {used:0.1f}G";
          interval = 15;
        };

        clock = {
          format = "{:%Y-%m-%d %H:%M}";
          interval = 60;
        };
      }
      // lib.optionalAttrs hasUpdates {
        # Only reads the cache: the eval itself runs hourly in
        # updates-check. Empty (hidden) until its first run.
        "custom/updates" = {
          exec = "cat ${updatesCache} 2>/dev/null || true";
          return-type = "json";
          interval = 60;
        };
      }
      // lib.optionalAttrs hasUsage {
        "custom/ai-usage" = {
          exec = lib.getExe aiUsage;
          return-type = "json";
          interval = 300;
          on-click = "${lib.getExe aiUsage} next";
          # The click's signal reruns exec, once the new choice is saved
          exec-on-event = false;
          signal = usageSignal;
        };
      }
      // lib.optionalAttrs (thermalPath != null) {
        # Built-in module: reads the millidegree file itself, no awk fork
        temperature = {
          hwmon-path = thermalPath;
          format = "{temperatureC} °C";
          interval = 15;
        };
      };
    in
    {
      options.waybarOledOutputs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "eDP-1" ];
        description = ''
          Sway outputs (names or identifiers) whose bar is true black and
          opaque, as with oledTheme, whatever the theme; the other outputs keep
          the theme's bar. For an OLED laptop panel on a host whose theme isn't
          OLED.
        '';
      };

      config = {
        # HM's on-failure treats SIGTERM as a clean exit, so an earlyoom kill
        # would leave the bar gone for the rest of the session
        systemd.user.services.waybar.Service.Restart = lib.mkForce "always";

        programs.waybar = {
          enable = true;
          systemd.enable = true;

          # With waybarOledOutputs: one bar for those outputs (CSS class "oled",
          # from its name) and one for every other output. In waybar a list of
          # only "!" entries matches no output, hence the trailing "*".
          settings =
            if oledOutputs == [ ] then
              [ bar ]
            else
              [
                (bar // { output = map (o: "!${o}") oledOutputs ++ [ "*" ]; })
                (
                  bar
                  // {
                    name = "oled";
                    output = oledOutputs;
                  }
                )
              ];

          style = ''
            * {
              border: none;
              border-radius: 0;
              font-family: "${c.fontFamily}";
              font-size: 13px;
              min-height: 0;
            }

            window#waybar {
              background: ${hexToRgba c.superDark (if c.blur then "0.5" else "1.0")};
              color: ${c.foreground};
            }

            #workspaces button {
              color: ${c.brightBlack};
              padding: 0 4px;
              background: transparent;
              /* rounded even in square themes (rounding = 0) */
              border-radius: ${toString (lib.max 4 (c.rounding / 2))}px;
            }

            #workspaces button.active,
            #workspaces button.focused {
              background: ${c.accent};
              color: ${c.background};
            }

            #workspaces button.urgent {
              color: ${c.red};
            }

            #submap, #mode {
              color: ${c.yellow};
              padding: 0 6px;
            }

            #clock {
              color: ${c.cyan};
              padding: 0 6px;
            }

            #battery {
              color: ${c.green};
              padding: 0 6px;
            }

            #battery.charging {
              color: ${c.yellow};
            }

            #battery.low {
              color: ${c.red};
            }

            #battery.critical:not(.charging) {
              color: ${c.background};
              background-color: ${c.red};
            }

            #idle_inhibitor.activated {
              color: ${c.yellow};
            }

            #disk {
              color: ${c.blue};
              padding: 0 6px;
            }

            #memory {
              color: ${c.magenta};
              padding: 0 6px;
            }

            #network {
              color: ${c.blue};
              padding: 0 6px;
            }

            #network.disconnected {
              color: ${c.brightBlack};
            }

            #custom-ai-usage {
              color: ${c.foreground};
              padding: 0 6px;
            }

            #custom-ai-usage.warning {
              color: ${c.yellow};
            }

            #custom-ai-usage.critical {
              color: ${c.red};
            }

            #custom-ai-usage.unknown {
              color: ${c.brightBlack};
            }

            #temperature {
              color: ${c.yellow};
              padding: 0 6px;
            }

            window#waybar.oled {
              background: #000000;
            }
          '';
        };
      };
    };
}
