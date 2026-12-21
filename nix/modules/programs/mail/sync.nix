{ ... }:
{
  # The mail-sync user service and its 5-minute timer, which run `notmuch new`
  # (whose hooks in notmuch.nix do the work), the failure notification, and
  # mail-move (run by preNew from stage 3, and by hand).
  flake.modules.homeManager.mail =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      notmuch = config.programs.notmuch.package;
      notifySend = "${pkgs.libnotify}/bin/notify-send";

      mailMove = pkgs.writeShellApplication {
        name = "mail-move";
        runtimeInputs = [
          notmuch
          pkgs.coreutils
          pkgs.gnused
          pkgs.util-linux
        ];
        text = builtins.readFile ../../../assets/mail/mail-move.sh;
      };

      # Exit 1 = skip the run (not a failure) while Bridge is stopped, during
      # its login, or offline (it closes its listeners without a connection).
      syncCondition = pkgs.writeShellScript "mail-sync-condition" ''
        ${pkgs.systemd}/bin/systemctl --user is-active --quiet protonmail-bridge.service || exit 1
        for _ in {1..60}; do
          (exec 3<>/dev/tcp/127.0.0.1/1143) 2>/dev/null && exit 0
          ${pkgs.coreutils}/bin/sleep 1
        done
        exit 1
      '';

      # A broken login or keyring would fail every 5 minutes; notify at most hourly.
      notifyFailed = pkgs.writeShellScript "mail-sync-failed" ''
        stamp=$XDG_RUNTIME_DIR/mail-sync-failed
        if [ -z "$(${pkgs.findutils}/bin/find "$stamp" -mmin -60 2>/dev/null)" ]; then
          ${pkgs.coreutils}/bin/touch "$stamp"
          log=$(${pkgs.systemd}/bin/journalctl --user -u mail-sync -n 3 -o cat 2>/dev/null || true)
          ${notifySend} -u critical -a mail 'Mail sync failed' "''${log:-journalctl --user -u mail-sync}"
        fi
      '';
    in
    {
      # The mail-move package, for preNew in notmuch.nix
      options.mailSync.mailMove = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = mailMove;
      };

      config = {
        home.packages = [ mailMove ];

        systemd.user.services.mail-sync = {
          Unit = {
            Description = "Sync Proton mail (mail-move, mbsync) and index it (notmuch)";
            # No Wants=: the timer must not start Bridge, e.g. during its CLI login.
            After = [ "protonmail-bridge.service" ];
            OnFailure = [ "mail-sync-failed.service" ];
          };
          Service = {
            Type = "oneshot";
            # A hung Bridge or a keyring prompt would otherwise keep the unit
            # activating forever: later timer runs do nothing, and no OnFailure.
            TimeoutStartSec = "10min";
            # preNew sees this and skips taking the lock again.
            Environment = [ "MAIL_SYNC_LOCKED=1" ];
            ExecCondition = "${syncCondition}";
            # One run at a time, also against `notmuch new` started elsewhere.
            ExecStart = "${pkgs.util-linux}/bin/flock -n -E 0 %t/mail-sync.lock ${notmuch}/bin/notmuch new";
          };
        };
        systemd.user.services.mail-sync-failed = {
          Unit.Description = "Notify that the mail sync failed";
          Service = {
            Type = "oneshot";
            ExecStart = "${notifyFailed}";
          };
        };

        systemd.user.timers.mail-sync = {
          Unit.Description = "Sync Proton mail every 5 minutes";
          Timer.OnCalendar = "*:0/5";
          Install.WantedBy = [ "timers.target" ];
        };
      };
    };
}
