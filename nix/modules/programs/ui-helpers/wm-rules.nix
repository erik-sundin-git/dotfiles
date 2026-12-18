{ ... }:
{
  flake.modules.homeManager.uiHelpers = {
    # Window rules for i3, sway and EXWM. Criteria differ (X11 class vs
    # Wayland app_id, and Electron apps report a generic app_id), so each
    # rule carries one per WM; a rule without one is skipped for that WM.
    # EXWM criteria are Emacs regexps, matched case-insensitively against
    # exwm-class-name / exwm-title (programs/exwm/exwm.nix translates the
    # command). Moves need --no-auto-back-and-forth: with
    # workspaceAutoBackAndForth, a move to the focused workspace would send
    # the window to the previous one instead.
    _module.args.wmWindowRules =
      let
        border = "border pixel 2";
      in
      [
        {
          sway.app_id = "firefox";
          i3.class = "(?i)firefox";
          command = border;
        }
        {
          sway = {
            app_id = "^firefox$";
            title = "^Picture-in-Picture$";
          };
          i3 = {
            class = "(?i)^firefox$";
            title = "^Picture-in-Picture$";
          };
          exwm = {
            class = "^firefox$";
            title = "^Picture-in-Picture$";
          };
          command = "floating enable";
        }
        {
          sway.app_id = "chromium";
          i3.class = "(?i)chromium";
          command = border;
        }
        {
          sway.app_id = "ungoogled-chromium";
          command = border;
        }
      ];
  };
}
