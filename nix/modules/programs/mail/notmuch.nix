{ ... }:
{
  flake.modules.homeManager.mail =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      stage = config.mailSync.stage;

      moveCmd = "${config.mailSync.mailMove}/bin/mail-move" + lib.optionalString (stage >= 5) " --spam";

      notifySend = "${pkgs.libnotify}/bin/notify-send";

      # Runs in postNew while the new mail still has tag:new. One notification
      # per sync: up to 5 "author; subject" lines, or just the count (first sync).
      notifyNew = ''
        n=$(notmuch count 'tag:arrived and tag:unread')
        if [ "$n" -gt 0 ]; then
          if [ "$n" -le 5 ]; then
            body=$(notmuch search --sort=newest-first 'tag:arrived and tag:unread' \
              | ${pkgs.gnused}/bin/sed -E 's/^thread:[0-9a-f]+ +[^[]*\[[^]]*\] //; s/ \([^()]*\)$//')
          else
            body="$n new messages"
          fi
          ${notifySend} -a mail -i mail-unread "New mail ($n)" "$body" || true
        fi
      '';

      # mail-move wrote why it held moves back (cap, failed moves; not .no-move,
      # which is deliberate). Notify at most hourly, like a failed sync.
      notifyHeld = ''
        held=$XDG_RUNTIME_DIR/mail-move-held
        if [ -e "$held" ] && [ "$(${pkgs.coreutils}/bin/cat "$held")" != no-move ]; then
          stamp=$XDG_RUNTIME_DIR/mail-move-held-notified
          if [ -z "$(${pkgs.findutils}/bin/find "$stamp" -mmin -60 2>/dev/null)" ]; then
            ${pkgs.coreutils}/bin/touch "$stamp"
            ${notifySend} -u critical -a mail 'Mail moves held' \
              "$(${pkgs.coreutils}/bin/cat "$held"). Check with mail-move --dry-run." || true
          fi
        fi
      '';
    in
    {
      # notmuch's hooks run the whole pipeline; the service and timer that
      # start it, and mail-move, are in sync.nix.
      accounts.email.accounts.proton.notmuch.enable = true;

      # The whole pipeline is `notmuch new`: preNew moves files for changed
      # tags (from stage 3) and runs mbsync, notmuch indexes, postNew tags.
      # Hook PATH holds only notmuch, so everything else uses store paths.
      programs.notmuch = {
        enable = true;
        settings = {
          new.tags = [ "new" ];
          new.ignore = [
            # [.] not \.: the config is a GLib key file, which rejects \. as an escape
            "/[.]mbsyncstate/"
            "/^[.]tags-/"
            ".no-move"
          ];
          search.exclude_tags = [
            "deleted"
            "spam"
          ];
          # unread/flagged/replied/draft <-> maildir flags, which mbsync syncs.
          maildir.synchronize_flags = true;
        };
        hooks.preNew = ''
          set -e
          # mail-move and mbsync must never overlap. mail-sync.service already
          # holds the lock; a `notmuch new` started elsewhere takes it here.
          if [ -z "''${MAIL_SYNC_LOCKED:-}" ]; then
            exec 9>"$XDG_RUNTIME_DIR/mail-sync.lock"
            ${pkgs.util-linux}/bin/flock -n 9 || { echo "mail sync already running" >&2; exit 1; }
            export MAIL_SYNC_LOCKED=1
          fi
          status=0
          ${lib.optionalString (stage >= 3) "${moveCmd} || status=$?"}
          ${config.programs.mbsync.package}/bin/mbsync proton
          # Database revision after mail-move and mbsync, before indexing:
          # postNew treats every message changed since then as just arrived,
          # which also catches a new copy of a known message (self-sent mail:
          # Sent first, then INBOX). Taken after mbsync so that tags changed
          # in Emacs while mbsync ran are not mistaken for arrivals.
          notmuch count --lastmod '*' | ${pkgs.coreutils}/bin/cut -f3 > "$HOME/Mail/.notmuch/last-rev"
          exit "$status"
        '';
        # Folders on Proton decide the tags. Local deletes and spam are only
        # reverted once mail-move would carry them out (stage 3 / 5); before
        # that they stay local.
        hooks.postNew = ''
          rev=$(${pkgs.coreutils}/bin/cat "$HOME/Mail/.notmuch/last-rev" 2>/dev/null || true)
          since=tag:new
          if [ -n "$rev" ]; then since="tag:new or lastmod:$((rev + 1)).."; fi
          # tag:arrived marks mail that came into INBOX in this sync (for the
          # notification); it is removed again below.
          notmuch tag --batch <<EOF
          +arrived -- ($since) and folder:"proton/INBOX" and not tag:inbox
          +inbox -- tag:arrived
          +sent -- folder:"proton/Sent" and not tag:sent
          +spam -inbox -- folder:"proton/Spam" and not tag:spam
          +deleted -inbox -- folder:"proton/Trash" and not tag:deleted
          -inbox -- tag:inbox and not tag:new and path:proton/** and not folder:"proton/INBOX"
          EOF
          ${lib.optionalString (stage >= 3) ''
            # While mail-move holds moves back, keep the tags: they are the
            # pending intent, and reverting them would drop it.
            if [ ! -e "$XDG_RUNTIME_DIR/mail-move-held" ]; then
              notmuch tag --batch <<EOF
            -deleted -- tag:deleted and path:proton/** and not folder:"proton/Trash"
            ${lib.optionalString (
              stage >= 5
            ) ''-spam -- tag:spam and path:proton/** and not folder:"proton/Spam"''}
            EOF
            fi
          ''}
          ${notifyHeld}

          ${notifyNew}
          notmuch tag -new -arrived -- tag:new or tag:arrived

          # Daily tag backup (custom tags live only here), kept for 14 days.
          dump=$HOME/Mail/.tags-$(${pkgs.coreutils}/bin/date +%F).gz
          notmuch dump --gzip --output="$dump.tmp" && ${pkgs.coreutils}/bin/mv "$dump.tmp" "$dump"
          ${pkgs.findutils}/bin/find "$HOME/Mail" -maxdepth 1 -name '.tags-*.gz' -mtime +14 -delete
        '';
      };
    };
}
