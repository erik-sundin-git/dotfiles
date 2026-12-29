{ ... }:
{
  flake.modules.homeManager.orgMcp =
    {
      config,
      lib,
      pkgs,
      pkgsUnstable,
      ...
    }:
    let
      cfg = config.orgMcp;
      state = "${config.xdg.stateHome}/org-mcp";
      tasks = if cfg.demo then "%h/.local/share/org-mcp/demo/notes/todo" else "%h/notes/todo";
      mount = if cfg.demo then "${tasks}:%h/notes/todo" else tasks;
      server = pkgs.local.org-mcp.override { inherit (pkgsUnstable) python3Packages; };
      client = pkgs.local.openai-mcp-tunnel-client;
      sandbox = {
        UMask = "0077";
        LimitCORE = 0;
        MemoryMax = "512M";
        TasksMax = 64;
        NoNewPrivileges = true;
        PrivateTmp = true;
        PrivateDevices = true;
        PrivateUsers = true;
        ProtectSystem = "strict";
        ProtectHome = "tmpfs";
        RestrictAddressFamilies = "AF_UNIX AF_INET AF_INET6";
        RestrictSUIDSGID = true;
        LockPersonality = true;
      };
    in
    {
      options.orgMcp = {
        enable = lib.mkEnableOption "Org tasks over OpenAI Secure MCP Tunnel";
        demo = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Mount the synthetic task directory instead of ~/notes/todo.";
        };
        gitlabInbox.enable = lib.mkEnableOption "import of pending tasks from a private GitLab inbox";
      };

      config = lib.mkIf cfg.enable {
        # Own the pilot's drop-in too. Its old BindPaths reset would otherwise
        # override the selected file. All executables now live in the Nix store.
        xdg.configFile."systemd/user/org-mcp.service.d/live.conf".text = ''
          [Service]
          BindPaths=${mount}
        '';

        systemd.user.services.org-mcp = {
          Unit = {
            Description = "Org tasks over OpenAI Secure MCP Tunnel";
            After = [ "network-online.target" ];
            ConditionFileNotEmpty = [
              "${state}/tunnel-id"
              "${state}/runtime-key"
            ];
            ConditionPathExists = "${tasks}/todo.org";
          };
          Service = sandbox // {
            ExecStart = lib.concatStringsSep " " [
              (lib.getExe' server "org-mcp-tunnel")
              (lib.getExe client)
              (lib.getExe server)
              "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
            ];
            LoadCredential = [
              "tunnel-id:${state}/tunnel-id"
              "runtime-key:${state}/runtime-key"
            ];
            RuntimeDirectory = "org-mcp";
            RuntimeDirectoryMode = "0700";
            StandardOutput = "null";
            StandardError = "null";
            Restart = "on-failure";
            RestartSec = 30;
            TimeoutStopSec = 15;
          };
          Install.WantedBy = [ "default.target" ];
        };

        systemd.user.services.org-mcp-inbox = lib.mkIf cfg.gitlabInbox.enable {
          Unit = {
            Description = "Import private GitLab inbox issues into Org";
            After = [ "network-online.target" ];
            ConditionFileNotEmpty = "${state}/gitlab";
            ConditionPathExists = "${tasks}/todo.org";
          };
          Service = sandbox // {
            Type = "oneshot";
            ExecStart = lib.getExe' server "org-mcp-inbox";
            LoadCredential = [ "gitlab:${state}/gitlab" ];
            BindPaths = [ mount ];
            TimeoutStartSec = 120;
          };
        };

        systemd.user.timers.org-mcp-inbox = lib.mkIf cfg.gitlabInbox.enable {
          Unit.Description = "Check the GitLab task inbox at login and every two minutes";
          Timer = {
            OnStartupSec = "10s";
            OnUnitInactiveSec = "2min";
            AccuracySec = "10s";
          };
          Install.WantedBy = [ "timers.target" ];
        };
      };
    };
}
