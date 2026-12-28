{ ... }:
{
  flake.installer.homeModules.chromium = {
    label = "Chromium (ungoogled)";
    order = 20;
  };

  flake.modules.homeManager.chromium =
    { pkgs, ... }:
    let
      # Pinned in nix/packages/chromium-extensions, refreshed by
      # `nix run .#update-extensions` (daily in CI)
      inherit (pkgs.local) chromium-extensions;
    in
    {
      programs.chromium = {
        enable = true;
        package = pkgs.ungoogled-chromium;

        # No CWS equivalent found for Firefox's lockedin-yt or besttimetracker.
        inherit (chromium-extensions) extensions;

        commandLineArgs = [
          # Chromium ignores --load-extension unless this feature is off
          "--disable-features=DisableLoadExtensionCommandLineSwitch"
          "--load-extension=${chromium-extensions.ublockOrigin}"
        ];
      };
    };

  # Chromium's search engines, taken from Firefox's list so the two stay the
  # same. Chromium only accepts them as system policy, hence the NixOS half
  # (imported by commonDesktop, on when the user has Chromium).
  flake.modules.nixos.chromiumSearch =
    { config, lib, ... }:
    let
      home = config.home-manager.users.${config.systemConstants.userName};
      inherit (home.programs.firefox.profiles.default) search;

      engines = search.engines // {
        # Built into Firefox, where only the alias is set
        google = search.engines.google // {
          urls = [
            {
              template = "https://www.google.com/search";
              params = [
                {
                  name = "q";
                  value = "{searchTerms}";
                }
              ];
            }
          ];
          definedAliases = [ search.engines.google.metaData.alias ];
        };
      };

      url =
        engine:
        let
          u = lib.head engine.urls;
        in
        "${u.template}?${lib.concatMapStringsSep "&" (p: "${p.name}=${p.value}") u.params}";

      # Featured engines get the alias with and without the @, the others only
      # without. Chromium allows three and ignores the whole list above that.
      isFeatured = name: name != search.default && name != "google";
    in
    {
      assertions = [
        {
          assertion = home.programs.chromium.enable -> lib.count isFeatured (lib.attrNames engines) <= 3;
          message = "chromiumSearch: Chromium allows at most 3 featured search engines, see isFeatured.";
        }
      ];

      programs.chromium = lib.mkIf home.programs.chromium.enable {
        enable = true;
        defaultSearchProviderEnabled = true;
        defaultSearchProviderSearchURL = url engines.${search.default};
        extraOpts = {
          DefaultSearchProviderName = search.default;
          SiteSearchSettings = lib.mapAttrsToList (name: engine: {
            name = if name == "google" then "Google" else name;
            shortcut = lib.removePrefix "@" (lib.head engine.definedAliases);
            url = url engine;
            featured = isFeatured name;
          }) engines;
        };
      };
    };
}
