{
  inputs,
  ...
}:

# nix/assets/emacs.d is based on minimal-emacs.d with package.el + use-package
# (GitHub-only packages through use-package's built-in `:vc`; no straight.el).
# Customisation lives in post-init.el; pre-init.el is empty. It is linked into
# ~/.emacs.d through home.file below.
# - Packages with native parts (vterm, pdf-tools) and the tree-sitter grammars
#   (bash, python, json, nix) come from nix (extraPackages, `:ensure nil`), so
#   no compiler is needed at runtime; the matching *-ts-modes are remapped
#   where present. eglot starts nixd (from devTools) for nix-mode when on PATH.
# - Generated elisp (nix-theme.el, nix-mail.el) carries no-byte-compile and is
#   loaded with an explicit .el: compile-angel would otherwise leave a .elc that
#   always wins (store mtimes are 1970). The font comes from
#   config.theme.fontFamily through nix-theme.el.
# - `emacs.systemTheme` (default off) styles Emacs with the desktop palette
#   (config.theme): nix-theme.el defines a `nix-system` theme from it and
#   enables it in place of the ef-bio theme post-init.el loads.
# - `emacs.texlive` (default: not on servers; off on the ISO) installs
#   texliveFull. Wayland hosts get emacs-pgtk from waylandBase. Package
#   auto-updates are skipped in the EXWM Emacs (EXWM_SESSION, set by
#   exwm-session).
{
  flake.modules.homeManager.emacs =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (config.systemConstants.system) type;
      dotPath = "${inputs.self}/nix/assets/emacs.d";
      # Falls back for hosts that pull in emacs without the theme module (live-iso).
      opacity = config.theme.opacity or 1.0;
      fontFamily = config.theme.fontFamily or "DejaVu Sans Mono";
      alphaBg = builtins.floor (opacity * 100);
      c = config.theme or { };

      # A deftheme built from the desktop palette: black is the raised surface
      # and brightBlack the muted (comment) color in every theme file.
      systemThemeEl =
        let
          face = name: spec: "   '(${name} ((t ${spec})))";
          faces = lib.mapAttrsToList face {
            default = ":foreground \"${c.foreground}\" :background \"${c.background}\"";
            cursor = ":background \"${c.cursor}\"";
            region = ":background \"${c.black}\" :extend t";
            hl-line = ":background \"${c.superDark}\" :extend t";
            highlight = ":background \"${c.black}\"";
            secondary-selection = ":background \"${c.black}\" :extend t";
            fringe = ":background \"${c.background}\"";
            vertical-border = ":foreground \"${c.black}\"";
            window-divider = ":foreground \"${c.black}\"";
            shadow = ":foreground \"${c.brightBlack}\"";
            link = ":foreground \"${c.accent}\" :underline t";
            link-visited = ":foreground \"${c.magenta}\" :underline t";
            minibuffer-prompt = ":foreground \"${c.accent}\" :weight bold";
            mode-line = ":foreground \"${c.foreground}\" :background \"${c.black}\" :box (:line-width 1 :color \"${c.accent}\")";
            mode-line-inactive = ":foreground \"${c.brightBlack}\" :background \"${c.superDark}\" :box (:line-width 1 :color \"${c.black}\")";
            header-line = ":foreground \"${c.foreground}\" :background \"${c.superDark}\"";
            tab-bar = ":foreground \"${c.brightBlack}\" :background \"${c.superDark}\"";
            tab-bar-tab = ":foreground \"${c.foreground}\" :background \"${c.black}\" :weight bold";
            tab-bar-tab-inactive = ":foreground \"${c.brightBlack}\" :background \"${c.superDark}\"";
            line-number = ":foreground \"${c.brightBlack}\"";
            line-number-current-line = ":foreground \"${c.accent}\" :weight bold";
            isearch = ":foreground \"${c.background}\" :background \"${c.accent}\" :weight bold";
            lazy-highlight = ":foreground \"${c.background}\" :background \"${c.yellow}\"";
            isearch-fail = ":foreground \"${c.background}\" :background \"${c.red}\"";
            match = ":foreground \"${c.background}\" :background \"${c.yellow}\"";
            show-paren-match = ":foreground \"${c.background}\" :background \"${c.accent}\" :weight bold";
            show-paren-mismatch = ":foreground \"${c.background}\" :background \"${c.red}\"";
            error = ":foreground \"${c.brightRed}\" :weight bold";
            warning = ":foreground \"${c.brightYellow}\" :weight bold";
            success = ":foreground \"${c.brightGreen}\" :weight bold";
            completions-common-part = ":foreground \"${c.accent}\"";
            font-lock-comment-face = ":foreground \"${c.brightBlack}\" :slant italic";
            font-lock-comment-delimiter-face = ":foreground \"${c.brightBlack}\" :slant italic";
            font-lock-doc-face = ":foreground \"${c.cyan}\" :slant italic";
            font-lock-string-face = ":foreground \"${c.green}\"";
            font-lock-keyword-face = ":foreground \"${c.magenta}\"";
            font-lock-builtin-face = ":foreground \"${c.brightMagenta}\"";
            font-lock-function-name-face = ":foreground \"${c.blue}\"";
            font-lock-variable-name-face = ":foreground \"${c.brightRed}\"";
            font-lock-type-face = ":foreground \"${c.yellow}\"";
            font-lock-constant-face = ":foreground \"${c.brightCyan}\"";
            font-lock-number-face = ":foreground \"${c.brightYellow}\"";
            font-lock-preprocessor-face = ":foreground \"${c.brightBlue}\"";
            font-lock-negation-char-face = ":foreground \"${c.red}\"";
            font-lock-warning-face = ":foreground \"${c.brightYellow}\" :weight bold";
            font-lock-regexp-grouping-construct = ":foreground \"${c.yellow}\"";
            font-lock-regexp-grouping-backslash = ":foreground \"${c.yellow}\"";
          };
        in
        ''
          ;; emacs.systemTheme: the desktop palette (config.theme, theme
          ;; "${config.selectedTheme or "?"}") as the Emacs theme, in place of ef-bio
          (deftheme nix-system "The desktop theme's palette, generated by nix.")
          (custom-theme-set-faces
           'nix-system
          ${lib.concatStringsSep "\n" faces})
          (provide-theme 'nix-system)
          (mapc #'disable-theme custom-enabled-themes)
          (enable-theme 'nix-system)
        '';
    in
    {
      options.emacs.systemTheme = lib.mkEnableOption ''
        styling Emacs with the desktop theme's palette (config.theme) instead
        of the ef-bio theme
      '';

      config.assertions = [
        {
          assertion = config.emacs.systemTheme -> c ? background;
          message = "emacs.systemTheme needs the theme module (config.theme).";
        }
      ];

      options.emacs.texlive = lib.mkEnableOption "texliveFull for Emacs (LaTeX export)" // {
        default = type != "server";
      };

      config.home.file =
        builtins.listToAttrs (
          map
            (f: {
              name = ".emacs.d/${f}";
              value.source = "${dotPath}/${f}";
            })
            [
              "post-init.el"
              "pre-early-init.el"
              "pre-init.el"
              "init.el"
              "early-init.el"
            ]
        )
        // {
          ".emacs.d/nix-theme.el".text = ''
            ;; -*- no-byte-compile: t; lexical-binding: t -*-
            ;; Generated from config.theme in nix. See programs/emacs/emacs.nix.
            (add-to-list 'default-frame-alist '(alpha-background . ${toString alphaBg}))
            ;; The theme's font (config.theme.fontFamily), like the terminal and
            ;; bar; post-init.el sets the size and weight before loading this.
            (set-face-attribute 'default nil :family ${builtins.toJSON fontFamily})
          ''
          + lib.optionalString config.emacs.systemTheme systemThemeEl
          + lib.optionalString (config.oledTheme or false) ''
            ;; OLED (config.oledTheme): the Emacs theme with a true black
            ;; background, reapplied whenever a theme is (re)loaded
            (defun my/oled-black (&rest _)
              (dolist (face '(default fringe line-number))
                (set-face-background face "#000000")))
            (add-hook 'enable-theme-functions #'my/oled-black)
            (my/oled-black)
          '';
        };
      config.services.emacs.enable = true;

      # Several GB; for org/LaTeX export on the machines used for writing
      config.home.packages = lib.optionals config.emacs.texlive [ pkgs.texliveFull ];

      config.programs.emacs = {
        enable = true;
        package = lib.mkDefault pkgs.emacs;
        # vterm and pdf-tools have native parts (vterm-module, epdfinfo):
        # prebuilt here instead of compiled at runtime by MELPA's copies,
        # which needed cmake/gcc/libtool (and poppler) on PATH
        extraPackages =
          epkgs: with epkgs; [
            nixfmt
            nix-mode
            ledger-mode
            vterm
            pdf-tools
            # Grammars for the *-ts-modes post-init.el remaps to
            (treesit-grammars.with-grammars (
              g: with g; [
                tree-sitter-bash
                tree-sitter-python
                tree-sitter-json
                tree-sitter-nix
              ]
            ))
          ];
      };
    };
}
