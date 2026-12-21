{ ... }:
{
  # homeManager.uiHelpers is split over programs/ui-helpers/; every file
  # contributes to the same module. It sets function-valued _module.args, so
  # a host can import it only once (one WM stack per host).
  flake.modules.homeManager.uiHelpers =
    { pkgs, lib, ... }:
    let
      # Notification listing a mode's keys while it is active. Needs dunst
      # (dunstctl closes it on exit).
      mkModeNotif =
        { modeTitle, bindings }:
        let
          keyWidth = lib.foldl (acc: b: lib.max acc (lib.stringLength b.key)) 0 bindings;
          rightPad =
            width: str:
            let
              padding = lib.max 0 (width - lib.stringLength str);
            in
            str + lib.concatStrings (builtins.genList (_: " ") padding);
          body = lib.concatStringsSep "\n" (map (b: "${rightPad keyWidth b.key}  ${b.description}") bindings);
        in
        {
          enter = pkgs.writeShellScript "mode-notif-enter" ''
            ${pkgs.libnotify}/bin/notify-send -u low -t 0 --print-id ${lib.escapeShellArg modeTitle} ${lib.escapeShellArg body} > "$XDG_RUNTIME_DIR/mode-notif"
          '';
          exit = pkgs.writeShellScript "mode-notif-exit" ''
            ${pkgs.dunst}/bin/dunstctl close "$(cat "$XDG_RUNTIME_DIR/mode-notif" 2>/dev/null)" 2>/dev/null
          '';
        };
    in
    {
      # Modal bindings (launch, power, ...) for i3 and sway from a data attrset
      # like swayBindingsData.modes: each mode shows its keys in a notification
      # while active. Returns { keybindings; modes; } for the WM's config.
      # A binding may have flags, such as "--no-repeat" (sway only), put
      # before its key; the notification shows the key alone.
      _module.args.mkWmModes =
        {
          modifier,
          modes,
          # i3 wants --no-startup-id so helper scripts don't spin the cursor
          exec ? "exec",
        }:
        let
          buildMode =
            name: mode:
            let
              notif = mkModeNotif {
                modeTitle = mode.title;
                bindings =
                  (map (b: {
                    key = b.key;
                    description = b.desc;
                  }) mode.bindings)
                  ++ [
                    {
                      key = "Esc/Spc";
                      description = "exit";
                    }
                  ];
              };
              exitAction = "${exec} ${notif.exit}; mode default";
              entryMod = mode.entryMod or "";
              entryPrefix = if entryMod == "" then "" else "${entryMod}+";
              innerBinds = lib.listToAttrs (
                map (
                  b:
                  lib.nameValuePair (lib.optionalString (b ? flags) "${b.flags} " + b.key) (
                    if mode.stayInMode or false then b.action else "${exec} ${notif.exit}; ${b.action}; mode default"
                  )
                ) mode.bindings
              );
            in
            {
              entryBind = lib.nameValuePair "${modifier}+${entryPrefix}${mode.entryKey}" "${exec} ${notif.enter}; mode ${name}";
              mode = lib.nameValuePair name (
                {
                  "Escape" = exitAction;
                  "space" = exitAction;
                }
                // innerBinds
              );
            };
          built = lib.mapAttrsToList buildMode modes;
        in
        {
          keybindings = lib.listToAttrs (map (m: m.entryBind) built);
          modes = lib.listToAttrs (map (m: m.mode) built);
        };
    };
}
