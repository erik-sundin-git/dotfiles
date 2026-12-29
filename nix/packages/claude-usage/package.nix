{
  writeShellApplication,
  coreutils,
  curl,
  gawk,
  jq,
}:

# Claude subscription limits from the (undocumented) endpoint behind /usage,
# as waybar custom-module JSON ({text, tooltip, class}). Used by waybar and the
# EXWM bar. Claude Code owns the token refresh; an expired token just shows
# "?", a rate limit the last good reading marked stale (resets_at lands just
# under the minute, hence the +30 s rounding).
writeShellApplication {
  name = "waybar-claude-usage";
  runtimeInputs = [
    coreutils
    curl
    gawk
    jq
  ];
  text = ''
    creds="$HOME/.claude/.credentials.json"
    # No output hides the module (not logged in)
    [ -r "$creds" ] || exit 0
    token=$(jq -r '.claudeAiOauth.accessToken // empty' "$creds")
    [ -n "$token" ] || exit 0

    # The endpoint rate-limits hard (429 with a retry-after of ~30 min), so
    # keep the last good reading and don't poll again before retry-after.
    cache="''${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage"
    mkdir -p "$cache"
    now=$(date +%s)
    stale() { # $1 = reason
      if [ -s "$cache/last.json" ]; then
        jq -c --arg why "$1" '.text += " ⏳" | .tooltip += "\n(stale: \($why))"' "$cache/last.json"
      else
        jq -cn --arg why "$1" '{text: "󰚩 ?", tooltip: "Claude usage unavailable: \($why)", class: "unknown"}'
      fi
      exit 0
    }

    until=$(cat "$cache/backoff-until" 2>/dev/null || echo 0)
    [ "$now" -ge "$until" ] || stale "rate limited until $(date -d "@$until" +%H:%M)"

    status=$(curl -s -m 10 -D "$cache/headers" -o "$cache/body" -w '%{http_code}' \
      https://api.anthropic.com/api/oauth/usage \
      -H "Authorization: Bearer $token" \
      -H "anthropic-beta: oauth-2025-04-20") || stale "network error"
    case "$status" in
      200) ;;
      429)
        retry=$(tr -d '\r' < "$cache/headers" | awk 'tolower($1) == "retry-after:" { print $2 }')
        echo $((now + ''${retry:-600})) > "$cache/backoff-until"
        stale "rate limited" ;;
      401) stale "token expired, run claude" ;;
      *) stale "HTTP $status" ;;
    esac
    usage=$(cat "$cache/body")

    jq -c '
      def pct: (.utilization // 0) | floor;
      def resets: if .resets_at then
          .resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z")
          | fromdateiso8601 + 30 | strflocaltime("%a %H:%M")
        else "—" end;
      (.five_hour | pct) as $s | (.seven_day | pct) as $w
      | ([$s, $w] | max) as $m
      | {
          text: "󰚩 \($s)% · \($w)%",
          tooltip: "Claude\nSession: \($s)% (resets \(.five_hour | resets))\nWeekly: \($w)% (resets \(.seven_day | resets))",
          class: (if $m >= 90 then "critical" elif $m >= 75 then "warning" else "normal" end)
        }
    ' <<< "$usage" | tee "$cache/last.json"
  '';
}
