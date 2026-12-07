{ ... }:
{
  # Firefox profile pieces, exposed as the `mozillaShared` module arg and
  # merged into the "default" profile (also kept apart so a second Mozilla
  # browser could reuse them).
  flake.modules.homeManager.mozillaShared =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      c = config.theme;
      r = toString c.rounding;
    in
    {
      # Dark Reader settings in the theme palette, to import by hand (Dark
      # Reader > Settings > Manage settings > Import). Nix can't write them:
      # once the extension has run, its storage lives in Firefox's IndexedDB.
      xdg.configFile."darkreader/settings.json".text = builtins.toJSON {
        enabled = true;
        syncSettings = false;
        theme = {
          mode = 1;
          brightness = 100;
          contrast = 100;
          grayscale = 0;
          sepia = 0;
          useFont = false;
          fontFamily = c.fontFamily;
          textStroke = 0;
          engine = "dynamicTheme";
          stylesheet = "";
          darkSchemeBackgroundColor = c.background;
          darkSchemeTextColor = c.foreground;
          lightSchemeBackgroundColor = "#dcdad7";
          lightSchemeTextColor = "#181a1b";
          scrollbarColor = c.black;
          selectionColor = c.accent;
          styleSystemControls = false;
          lightColorScheme = "Default";
          darkColorScheme = "Default";
          immediateModify = false;
        };
      };

      _module.args.mozillaShared = {
        search = {
          force = true;
          default = "ddg";
          privateDefault = "ddg";

          engines = {
            # Proxied Google results without the tracking.
            "Startpage" = {
              urls = [
                {
                  template = "https://www.startpage.com/sp/search";
                  params = [
                    {
                      name = "query";
                      value = "{searchTerms}";
                    }
                  ];
                }
              ];
              icon = "https://www.startpage.com/favicon.ico";
              definedAliases = [ "@sp" ];
            };

            google.metaData.alias = "@g";

            "Nix Packages" = {
              urls = [
                {
                  template = "https://search.nixos.org/packages";
                  params = [
                    {
                      name = "channel";
                      value = "unstable";
                    }
                    {
                      name = "query";
                      value = "{searchTerms}";
                    }
                  ];
                }
              ];
              icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
              definedAliases = [ "@np" ];
            };

            "Nix Options" = {
              urls = [
                {
                  template = "https://search.nixos.org/options";
                  params = [
                    # Options of the release the hosts run (packages stay on
                    # unstable: pkgsUnstable is used a lot)
                    {
                      name = "channel";
                      value = lib.trivial.release;
                    }
                    {
                      name = "query";
                      value = "{searchTerms}";
                    }
                  ];
                }
              ];
              icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
              definedAliases = [ "@no" ];
            };

            "NixOS Wiki" = {
              urls = [
                {
                  template = "https://wiki.nixos.org/w/index.php";
                  params = [
                    {
                      name = "search";
                      value = "{searchTerms}";
                    }
                  ];
                }
              ];
              icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
              definedAliases = [ "@nw" ];
            };
          };
        };

        settings = {
          "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
          "browser.uidensity" = 1;
          "extensions.autoDisableScopes" = 0;
          "browser.translations.automaticallyPopup" = false;

          # Minimal UI: horizontal tabs (shown on hover), no titlebar/bookmarks strip; userChrome
          # below does the rest. The sidebar prefs are set explicitly because
          # Firefox keeps the old vertical-tabs values in prefs.js otherwise.
          "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
          "sidebar.revamp" = false;
          "sidebar.verticalTabs" = false;
          "browser.tabs.inTitlebar" = 0;
          "browser.toolbars.bookmarks.visibility" = "never";
          # Hardware video decode prefs are per GPU; see intel-video-decode.nix
          # Extensions come from NUR, pinned by flake.lock: don't let Firefox
          # update them behind nix's back
          "extensions.update.enabled" = false;
          "extensions.update.autoUpdateDefault" = false;

          # Follow the system theme past the chrome: dark content, the theme's
          # background behind pages before they paint (no white flash), and
          # text selection in the accent color like GTK.
          "layout.css.prefers-color-scheme.content-override" = 0;
          "browser.display.background_color" = c.background;
          "browser.display.background_color.dark" = c.background;
          "browser.display.foreground_color" = c.foreground;
          "browser.display.foreground_color.dark" = c.foreground;
          "ui.highlight" = c.accent;
          "ui.highlighttext" = c.background;
        };

        # Recolors compact-dark from config.theme and strips the nav bar down to
        # the urlbar, extensions and menu (vimium covers back/forward/reload).
        userChrome = ''
          :root {
            --toolbar-bgcolor: ${c.background} !important;
            --toolbar-color: ${c.foreground} !important;
            --toolbar-field-background-color: ${c.superDark} !important;
            --toolbar-field-focus-background-color: ${c.superDark} !important;
            --toolbar-field-color: ${c.foreground} !important;
            --toolbar-field-focus-color: ${c.foreground} !important;
            --toolbar-field-border-color: transparent !important;
            --toolbar-field-focus-border-color: ${c.accent} !important;
            --sidebar-background-color: ${c.superDark} !important;
            --sidebar-text-color: ${c.foreground} !important;
            --tab-selected-bgcolor: ${c.black} !important;
            --tab-selected-textcolor: ${c.foreground} !important;
            --focus-outline-color: ${c.accent} !important;
            --arrowpanel-background: ${c.background} !important;
            --arrowpanel-color: ${c.foreground} !important;
            --arrowpanel-border-color: ${c.black} !important;
            --tab-border-radius: ${r}px !important;
            --toolbarbutton-border-radius: ${r}px !important;
            --urlbar-margin-inline: 0 !important;
            --chrome-content-separator-color: transparent !important;

            /* Frame, behind the toolbars (compact-dark's own gray otherwise) */
            --lwt-accent-color: ${c.background} !important;
            --lwt-text-color: ${c.foreground} !important;
            --toolbox-bgcolor: ${c.background} !important;
            --toolbox-textcolor: ${c.foreground} !important;

            /* Design tokens: primary buttons, links, toggles in panels */
            --color-accent-primary: ${c.accent} !important;
            --color-accent-primary-hover: color-mix(in srgb, ${c.accent} 85%, ${c.foreground}) !important;
            --color-accent-primary-active: color-mix(in srgb, ${c.accent} 70%, ${c.foreground}) !important;
            --button-text-color-primary: ${c.background} !important;
            --link-color: ${c.accent} !important;
            --background-color-canvas: ${c.background} !important;
            --text-color: ${c.foreground} !important;
            --text-color-deemphasized: ${c.brightBlack} !important;
            --border-color: ${c.black} !important;

            /* Buttons and tabs */
            --toolbarbutton-hover-background: ${c.black} !important;
            --toolbarbutton-active-background: ${c.brightBlack} !important;
            --tab-hover-background-color: ${c.black} !important;
            --tab-selected-outline-color: transparent !important;
            --tab-loading-fill: ${c.accent} !important;
            --tab-attention-icon-color: ${c.accent} !important;
            --sidebar-border-color: transparent !important;

            /* Urlbar: identity box and results dropdown */
            --urlbar-box-bgcolor: ${c.black} !important;
            --urlbar-box-hover-bgcolor: ${c.brightBlack} !important;
            --urlbar-box-text-color: ${c.foreground} !important;
            --urlbarView-highlight-background: ${c.accent} !important;
            --urlbarView-highlight-color: ${c.background} !important;
            --urlbarView-hover-background: ${c.black} !important;
            --urlbarView-separator-color: ${c.black} !important;
            --urlbarView-action-color: ${c.brightBlack} !important;
            --urlbarView-url-color: ${c.accent} !important;

            /* Menus and panels */
            --menu-background-color: ${c.background} !important;
            --menu-color: ${c.foreground} !important;
            --menu-border-color: ${c.black} !important;
            --menuitem-hover-background-color: ${c.black} !important;
            --menu-disabled-color: ${c.brightBlack} !important;
            --panel-background: ${c.background} !important;
            --panel-color: ${c.foreground} !important;
            --panel-border-color: ${c.black} !important;
            --panel-separator-color: ${c.black} !important;
            --panel-item-hover-bgcolor: ${c.black} !important;
            --panel-item-active-bgcolor: ${c.brightBlack} !important;
            --arrowpanel-dimmed: ${c.black} !important;
            --arrowpanel-dimmed-further: ${c.brightBlack} !important;
            --input-bgcolor: ${c.superDark} !important;
            --input-color: ${c.foreground} !important;
          }

          /* Selected tab: accent bar along the top, like the focused window
             border */
          .tabbrowser-tab[selected] .tab-background {
            box-shadow: inset 0 2px 0 ${c.accent} !important;
          }

          #urlbar-input::selection,
          .searchbar-textbox::selection {
            background-color: ${c.accent} !important;
            color: ${c.background} !important;
          }

          #urlbar-input {
            font-family: "${c.fontFamily}" !important;
          }

          menupopup,
          panel {
            --panel-border-radius: ${r}px !important;
          }

          #navigator-toolbox,
          #nav-bar {
            background-color: var(--toolbar-bgcolor) !important;
            border: none !important;
          }

          #nav-bar {
            padding-block: 2px !important;
          }

          /* Tab strip hidden until the toolbar area is hovered or focused;
             it pushes the nav bar and page down when it appears */
          #TabsToolbar {
            transition: max-height 150ms ease !important;
            max-height: 40px !important;
            overflow: hidden !important;
          }

          #navigator-toolbox:not(:hover):not(:focus-within) #TabsToolbar {
            max-height: 0 !important;
            min-height: 0 !important;
          }

          #urlbar-background {
            border-radius: ${r}px !important;
          }

          #back-button,
          #forward-button,
          #reload-button,
          #stop-button,
          #home-button,
          #firefox-view-button,
          #alltabs-button,
          #fxa-toolbar-menu-button,
          #sidebar-button,
          #nav-bar toolbarspring,
          #tracking-protection-icon-container,
          #identity-icon-label {
            display: none !important;
          }
        '';

        # The browser's own pages (new tab, settings, add-ons, about:*) in the
        # theme palette. Web pages are left to the site (and Dark Reader).
        userContent = ''
          @-moz-document url-prefix("about:") {
            :root {
              --in-content-page-background: ${c.background} !important;
              --in-content-page-color: ${c.foreground} !important;
              --in-content-text-color: ${c.foreground} !important;
              --in-content-deemphasized-text: ${c.brightBlack} !important;
              --in-content-box-background: ${c.superDark} !important;
              --in-content-box-border-color: ${c.black} !important;
              --in-content-border-color: ${c.black} !important;
              --in-content-item-hover: ${c.black} !important;
              --in-content-item-selected: ${c.accent} !important;
              --in-content-item-selected-text: ${c.background} !important;
              --in-content-button-background: ${c.black} !important;
              --in-content-button-background-hover: ${c.brightBlack} !important;
              --in-content-primary-button-background: ${c.accent} !important;
              --in-content-primary-button-text-color: ${c.background} !important;
              --in-content-link-color: ${c.accent} !important;
              --in-content-focus-outline-color: ${c.accent} !important;
              --color-accent-primary: ${c.accent} !important;
              --color-accent-primary-hover: color-mix(in srgb, ${c.accent} 85%, ${c.foreground}) !important;
              --color-accent-primary-active: color-mix(in srgb, ${c.accent} 70%, ${c.foreground}) !important;
              --button-text-color-primary: ${c.background} !important;
              --link-color: ${c.accent} !important;
              --background-color-canvas: ${c.background} !important;
              --background-color-box: ${c.superDark} !important;
              --text-color: ${c.foreground} !important;
              --text-color-deemphasized: ${c.brightBlack} !important;
              --border-color: ${c.black} !important;
              --border-color-card: ${c.black} !important;

              --newtab-background-color: ${c.background} !important;
              --newtab-background-color-secondary: ${c.superDark} !important;
              --newtab-text-primary-color: ${c.foreground} !important;
              --newtab-text-secondary-color: ${c.brightBlack} !important;
              --newtab-primary-action-background: ${c.accent} !important;
              --newtab-element-hover-color: ${c.black} !important;
              --newtab-border-color: ${c.black} !important;
            }

            ::selection {
              background-color: ${c.accent} !important;
              color: ${c.background} !important;
            }
          }
        '';

        extensions = with pkgs.nur.repos.rycee.firefox-addons; [
          ublock-origin
          bitwarden
          darkreader
          sponsorblock
          consent-o-matic
          vimium
          lockedin-yt
          (buildFirefoxXpiAddon {
            pname = "besttimetracker";
            version = "4.3.0";
            addonId = "{a8cf72f7-09b7-4cd4-9aaa-7a023bf09916}";
            url = "https://addons.mozilla.org/firefox/downloads/file/4799246/besttimetracker-4.3.0.xpi";
            sha256 = "sha256-EQGwx7ps+QV8HdLGQPcNHCWkj10IhDGthrOoYjyQwO0=";
            meta = { };
          })
        ];
      };
    };
}
