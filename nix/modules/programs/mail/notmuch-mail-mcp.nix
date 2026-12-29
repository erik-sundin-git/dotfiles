{ ... }:
{
  flake.modules.homeManager.notmuchMailMcp =
    {
      config,
      lib,
      pkgs,
      pkgsUnstable,
      ...
    }:
    let
      cfg = config.notmuchMailMcp;
      database = config.accounts.email.maildirBasePath;
      profile = "${config.xdg.configHome}/mail-mcp/mail-mcp.yaml";
      runtimeKey = "${config.xdg.stateHome}/mail-mcp/runtime-key";

      # Stable's MCP 1.x is older than the server's minimum. Use the same
      # Python environment as the pilot, with the host's own notmuch.
      server = pkgs.local.notmuch-mail-mcp.override {
        inherit (pkgsUnstable) python3Packages;
        notmuch = config.programs.notmuch.package;
      };
      openaiMcpTunnelClient = pkgs.local.openai-mcp-tunnel-client;

      # Bind only inside the unit. An existing standalone config.toml cannot
      # extend the grants, and Home Manager never overwrites it.
      policy = (pkgs.formats.toml { }).generate "notmuch-mail-mcp.toml" {
        inherit database;
        allow_tags = cfg.allowedTags;
        allow_folders = [ ];
      };

      # Reuse the private tunnel ID, ignoring the profile's standalone
      # executable, key path, endpoints and logging settings.
      startTunnel = pkgs.writeShellApplication {
        name = "start-notmuch-mail-mcp-tunnel";
        text = ''
          id=$(${pkgs.yq-go}/bin/yq -er '.control_plane.tunnel_id' "$CREDENTIALS_DIRECTORY/profile")
          [[ "$id" =~ ^tunnel_[a-zA-Z0-9]+$ ]] || exit 1
          exec ${pkgs.coreutils}/bin/env -i \
            HOME="$HOME" SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt \
            CONTROL_PLANE_TUNNEL_ID="$id" \
            ${lib.getExe openaiMcpTunnelClient} run \
            --control-plane.api-key "file:$CREDENTIALS_DIRECTORY/runtime-key" \
            --mcp.command ${lib.getExe server} \
            --mcp.max-concurrent-requests 1 \
            --mcp.stdio-send-initialized-notification \
            --health.unix-socket "$RUNTIME_DIRECTORY/health.sock" \
            --admin-ui.enabled=false --tracing.enabled=false \
            --log.format json --log.level warn --log.http-raw-unsafe=false
        '';
      };
    in
    {
      options.notmuchMailMcp = {
        enable = lib.mkEnableOption "read-only notmuch access over OpenAI Secure MCP Tunnel";
        allowedTags = lib.mkOption {
          type = lib.types.listOf (lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9_.+-]{0,63}");
          default = [ ];
          description = ''
            Grant access to messages with any of these exact notmuch tags.
            Empty denies all. Spam and deleted messages are always excluded.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.programs.notmuch.enable;
            message = "notmuchMailMcp requires programs.notmuch.enable.";
          }
          {
            assertion = builtins.length cfg.allowedTags <= 32;
            message = "notmuchMailMcp accepts at most 32 tags.";
          }
        ];

        systemd.user.services.notmuch-mail-mcp-tunnel = {
          Unit = {
            Description = "Read selected notmuch messages through OpenAI Secure MCP Tunnel";
            ConditionFileNotEmpty = [
              profile
              runtimeKey
            ];
            ConditionPathIsDirectory = "${database}/.notmuch";
          };
          Service = {
            ExecStart = lib.getExe startTunnel;
            Restart = "on-failure";
            RestartSec = 30;
            TimeoutStopSec = 15;
            RuntimeDirectory = "notmuch-mail-mcp-tunnel";
            RuntimeDirectoryMode = "0700";
            LoadCredential = [
              "profile:${profile}"
              "runtime-key:${runtimeKey}"
            ];
            UMask = "0077";
            StandardOutput = "null";
            StandardError = "null";
            LimitCORE = 0;
            MemoryMax = "512M";
            TasksMax = 64;
            NoNewPrivileges = true;
            PrivateTmp = true;
            PrivateDevices = true;
            PrivateUsers = true;
            ProtectSystem = "strict";
            ProtectHome = "tmpfs";
            BindReadOnlyPaths = [
              database
              "${policy}:%h/.config/mail-mcp/config.toml"
            ];
            RestrictAddressFamilies = "AF_UNIX AF_INET AF_INET6";
            RestrictSUIDSGID = true;
            LockPersonality = true;
          };
          Install.WantedBy = [ "default.target" ];
        };
      };
    };
}
