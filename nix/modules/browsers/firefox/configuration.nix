{ lib, ... }:
let
  # Firefox as the default browser
  defaultApplications = lib.genAttrs [
    "text/html"
    "application/xhtml+xml"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ] (_: "firefox.desktop");
in
{
  flake.modules.homeManager.firefox =
    {
      config,
      pkgs,
      mozillaShared,
      ...
    }:
    {
      # firefox.desktop with GDK_BACKEND unset and HOME set, in
      # ~/.local/share/applications (ahead of the package's copy). Bolt runs
      # RuneLite with GDK_BACKEND=x11 (Firefox on XWayland) and HOME in its
      # own data dir (no ~/.mozilla there, so Firefox made a fresh profile).
      xdg.dataFile."applications/firefox.desktop".source = pkgs.runCommand "firefox.desktop" { } ''
        sed 's|^Exec=firefox |Exec=env -u GDK_BACKEND HOME=${config.home.homeDirectory} firefox |' \
          ${config.programs.firefox.finalPackage}/share/applications/firefox.desktop > $out
      '';

      # The defaults again, in the user profile's etc/xdg (on XDG_CONFIG_DIRS).
      # Bolt runs RuneLite in a bubblewrap FHS env without /etc/xdg, where
      # xdg-open otherwise picks the first https handler it finds: Chromium.
      home.packages = [
        (pkgs.writeTextDir "etc/xdg/mimeapps.list" (
          lib.generators.toINI { } { "Default Applications" = defaultApplications; }
        ))
      ];

      programs.firefox = {
        enable = true;
        # Legacy path; HM 26.05 defaults to XDG only for new stateVersions.
        configPath = ".mozilla/firefox";

        policies = {
          DontCheckDefaultBrowser = true;
          DisableTelemetry = true;
          DisableFirefoxStudies = true;
          DisablePocket = true;
        };

        profiles."default" = {
          # DDG's Swedish results are poor.
          search = mozillaShared.search // {
            default = "Startpage";
            privateDefault = "Startpage";
          };
          settings = mozillaShared.settings // {
            "browser.startup.homepage" = "https://www.youtube.com";
          };
          extensions.packages = mozillaShared.extensions;
          inherit (mozillaShared) userChrome userContent;
        };
      };
    };

  # Firefox as the default browser, in /etc/xdg/mimeapps.list. Not HM's
  # xdg.mimeApps: that would take over ~/.config/mimeapps.list, where apps
  # (claude-code, Proton Mail, Discord, ...) register their own URL handlers.
  flake.modules.nixos.commonDesktop.xdg.mime = { inherit defaultApplications; };
}
