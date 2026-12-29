{
  writeShellApplication,
  coreutils,
  jq,
}:

# ChatGPT subscription limits for Codex, as waybar custom-module JSON ({text,
# tooltip, class}) like claude-usage. Asks `codex app-server` (JSON-RPC over
# stdio), which also refreshes the login token. codex comes from PATH, so it is
# the version the host installs. On an error it shows the last good reading
# marked stale, or "?".
writeShellApplication {
  name = "waybar-codex-usage";
  runtimeInputs = [
    coreutils
    jq
  ];
  text = ''
    # No output hides the module (not logged in)
    [ -r "''${CODEX_HOME:-$HOME/.codex}/auth.json" ] || exit 0
    command -v codex >/dev/null || exit 0

    cache="''${XDG_CACHE_HOME:-$HOME/.cache}/codex-usage"
    mkdir -p "$cache"
    stale() { # $1 = reason
      if [ -s "$cache/last.json" ]; then
        jq -c --arg why "$1" '.text += " ⏳" | .tooltip += "\n(stale: \($why))"' "$cache/last.json"
      else
        jq -cn --arg why "$1" '{text: "󰆍 ?", tooltip: "Codex usage unavailable: \($why)", class: "unknown"}'
      fi
      exit 0
    }

    # The server exits when its stdin closes, so keep that open until the reply
    trap "" PIPE
    coproc SERVER { exec timeout 20 codex app-server 2>/dev/null; }
    exec {from}<&"''${SERVER[0]}" {to}>&"''${SERVER[1]}"
    printf '%s\n' \
      '{"id":1,"method":"initialize","params":{"clientInfo":{"name":"waybar","version":"1"}}}' \
      '{"method":"initialized"}' \
      '{"id":2,"method":"account/rateLimits/read"}' >&"$to" || true
    reply=""
    while IFS= read -r -t 15 line <&"$from"; do
      if jq -e '.id == 2' <<< "$line" >/dev/null 2>&1; then
        reply=$line
        break
      fi
    done
    kill "$SERVER_PID" 2>/dev/null || true

    [ -n "$reply" ] || stale "no answer from codex"
    error=$(jq -r '.error.message // empty' <<< "$reply")
    [ -z "$error" ] || stale "$error"

    # Which windows exist depends on the plan, so name them by their length
    out=$(jq -c '
      def name: if . == 300 then "Session" elif . == 10080 then "Weekly"
        elif . == null then "Limit" else "\(. / 60 | floor) h" end;
      def resets: if . then strflocaltime("%a %H:%M") else "—" end;
      [.result.rateLimits | .primary, .secondary | values]
      | sort_by(.windowDurationMins)
      | if . == [] then empty else . end
      | map(.usedPercent |= floor)
      | (map(.usedPercent) | max) as $m
      | {
          text: ("󰆍 " + (map("\(.usedPercent)%") | join(" · "))),
          tooltip: (["Codex"] + map("\(.windowDurationMins | name): \(.usedPercent)% (resets \(.resetsAt | resets))") | join("\n")),
          class: (if $m >= 90 then "critical" elif $m >= 75 then "warning" else "normal" end)
        }
    ' <<< "$reply") || stale "unexpected answer"
    [ -n "$out" ] || stale "no limits reported"
    printf '%s\n' "$out" | tee "$cache/last.json"
  '';
}
