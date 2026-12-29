{
  flake.modules.nixos.chatgpt =
    {
      config,
      lib,
      pkgs,
      pkgsUnstable,
      ...
    }:
    let
      inherit (config.systemConstants) system userName;
      remoteControl = config.chatgpt.remoteControl.enable;
    in
    {
      options.chatgpt.remoteControl.enable = lib.mkEnableOption "Codex remote control at boot and after logout";

      config = {
        environment.systemPackages = [
          pkgsUnstable.codex
        ]
        ++ lib.optional (system.type != "server") pkgsUnstable.chatgpt
        ++ lib.optional remoteControl pkgs.bubblewrap;

        users.users.${userName}.linger = lib.mkIf remoteControl true;
        home-manager.users.${userName}.systemd.user.services.codex-remote-control = lib.mkIf remoteControl {
          Unit.Description = "Codex remote control";
          Service = {
            ExecStart = "${pkgsUnstable.codex}/bin/codex remote-control --no-daemon";
            Restart = "always";
            RestartSec = 10;
          };
          Install.WantedBy = [ "default.target" ];
        };
      };
    };
}
