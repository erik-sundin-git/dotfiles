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
    in
    {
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
