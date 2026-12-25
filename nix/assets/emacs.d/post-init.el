;;; post-init.el --- DESCRIPTION -*- no-byte-compile: t; lexical-binding: t; -*-

;;;;;;;;;;;;;;;;;;;;;;;;
;; NATIVE COMPILATION ;;
;;;;;;;;;;;;;;;;;;;;;;;;

;; Native compilation enhances Emacs performance by converting Elisp code into
;; native machine code, resulting in faster execution and improved
;; responsiveness.
;;
;; Ensure adding the following compile-angel code at the very beginning
;; of your `~/.emacs.d/post-init.el` file, before all other packages.
(use-package compile-angel
  :demand t
  :ensure t
  :custom
  ;; Set `compile-angel-verbose` to nil to suppress output from compile-angel.
  ;; Drawback: The minibuffer will not display compile-angel's actions.
  (compile-angel-verbose t)

  :config
  ;; The following directive prevents compile-angel from compiling your init
  ;; files. If you choose to remove this push to `compile-angel-excluded-files'
  ;; and compile your pre/post-init files, ensure you understand the
  ;; implications and thoroughly test your code. For example, if you're using
  ;; the `use-package' macro, you'll need to explicitly add:
  ;; (eval-when-compile (require 'use-package))
  ;; at the top of your init file.
  (push "/init.el" compile-angel-excluded-files)
  (push "/early-init.el" compile-angel-excluded-files)
  (push "/pre-init.el" compile-angel-excluded-files)
  (push "/post-init.el" compile-angel-excluded-files)
  (push "/pre-early-init.el" compile-angel-excluded-files)
  (push "/post-early-init.el" compile-angel-excluded-files)

  (setq compile-angel-predicate-function
        (lambda (file) (not (string-prefix-p "/nix/store" file))))

  ;; A local mode that compiles .el files whenever the user saves them.
  ;; (add-hook 'emacs-lisp-mode-hook #'compile-angel-on-save-local-mode)

  ;; A global mode that compiles .el files prior to loading them via `load' or
  ;; `require'. Additionally, it compiles all packages that were loaded before
  ;; the mode `compile-angel-on-load-mode' was activated.
  (compile-angel-on-load-mode 1))


;;;;;;;;;;;;;;;;
;; AUTOREVERT ;;
;;;;;;;;;;;;;;;;

;; Auto-revert in Emacs is a feature that automatically updates the
;; contents of a buffer to reflect changes made to the underlying file
;; on disk.
(use-package autorevert
  :ensure nil
  :commands (auto-revert-mode global-auto-revert-mode)
  :hook
  (after-init . global-auto-revert-mode)
  :custom
  (auto-revert-interval 3)
  (auto-revert-remote-files nil)
  (auto-revert-use-notify t)
  (auto-revert-avoid-polling nil)
  (auto-revert-verbose t))

;; Recentf is an Emacs package that maintains a list of recently
;; accessed files, making it easier to reopen files you have worked on
;; recently.
(use-package recentf
  :ensure nil
  :commands (recentf-mode recentf-cleanup)
  :hook
  (after-init . recentf-mode)

  :custom
  (recentf-auto-cleanup (if (daemonp) 300 'never))
  (recentf-exclude
   (list "\\.tar$" "\\.tbz2$" "\\.tbz$" "\\.tgz$" "\\.bz2$"
         "\\.bz$" "\\.gz$" "\\.gzip$" "\\.xz$" "\\.zip$"
         "\\.7z$" "\\.rar$"
         "COMMIT_EDITMSG\\'"
         "\\.\\(?:gz\\|gif\\|svg\\|png\\|jpe?g\\|bmp\\|xpm\\)$"
         "-autoloads\\.el$" "autoload\\.el$"))

  :config
  ;; A cleanup depth of -90 ensures that `recentf-cleanup' runs before
  ;; `recentf-save-list', allowing stale entries to be removed before the list
  ;; is saved by `recentf-save-list', which is automatically added to
  ;; `kill-emacs-hook' by `recentf-mode'.
  (add-hook 'kill-emacs-hook #'recentf-cleanup -90))

;; savehist is an Emacs feature that preserves the minibuffer history between
;; sessions. It saves the history of inputs in the minibuffer, such as commands,
;; search strings, and other prompts, to a file. This allows users to retain
;; their minibuffer history across Emacs restarts.
(use-package savehist
  :ensure nil
  :commands (savehist-mode savehist-save)
  :hook
  (after-init . savehist-mode)
  :custom
  (savehist-autosave-interval 600)
  (savehist-additional-variables
   '(kill-ring                        ; clipboard
     register-alist                   ; macros
     mark-ring global-mark-ring       ; marks
     search-ring regexp-search-ring)))

;; save-place-mode enables Emacs to remember the last location within a file
;; upon reopening. This feature is particularly beneficial for resuming work at
;; the precise point where you previously left off.
(use-package saveplace
  :ensure nil
  :commands (save-place-mode save-place-local-mode)
  :hook
  (after-init . save-place-mode)
  :custom
  (save-place-limit 400))

;; Enable `auto-save-mode' to prevent data loss. Use `recover-file' or
;; `recover-session' to restore unsaved changes.
(setq auto-save-default t)

(setq auto-save-interval 300)
(setq auto-save-timeout 30)

;;;;;;;;;;;;;;;;;;;;;
;; CODE COMPLETION ;;
;;;;;;;;;;;;;;;;;;;;;

;; Corfu enhances in-buffer completion by displaying a compact popup with
;; current candidates, positioned either below or above the point. Candidates
;; can be selected by navigating up or down.
(use-package corfu
  :ensure t
  :commands (corfu-mode global-corfu-mode)

  :hook ((prog-mode . corfu-mode)
         (shell-mode . corfu-mode)
         (eshell-mode . corfu-mode))

  :custom
  ;; Hide commands in M-x which do not apply to the current mode.
  (read-extended-command-predicate #'command-completion-default-include-p)
  ;; Disable Ispell completion function. As an alternative try `cape-dict'.
  (text-mode-ispell-word-completion nil)
  (tab-always-indent 'complete)

  ;; Enable Corfu
  :config
  (global-corfu-mode))

;; Cape, or Completion At Point Extensions, extends the capabilities of
;; in-buffer completion. It integrates with Corfu or the default completion UI,
;; by providing additional backends through completion-at-point-functions.
(use-package cape
  :ensure t
  :commands (cape-dabbrev cape-file cape-elisp-block)
  :bind ("C-c p" . cape-prefix-map)
  :init
  ;; Add to the global default value of `completion-at-point-functions' which is
  ;; used by `completion-at-point'.
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'cape-elisp-block))


;; Vertico provides a vertical completion interface, making it easier to
;; navigate and select from completion candidates (e.g., when `M-x` is pressed).
(use-package vertico
  ;; (Note: It is recommended to also enable the savehist package.)
  :ensure t
  :config
  (vertico-mode))

;; Vertico leverages Orderless' flexible matching capabilities, allowing users
;; to input multiple patterns separated by spaces, which Orderless then
;; matches in any order against the candidates.
(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles partial-completion)))))

;; Marginalia allows Embark to offer you preconfigured actions in more contexts.
;; In addition to that, Marginalia also enhances Vertico by adding rich
;; annotations to the completion candidates displayed in Vertico's interface.
(use-package marginalia
  :ensure t
  :commands (marginalia-mode marginalia-cycle)
  :hook (after-init . marginalia-mode))

;; Embark integrates with Consult and Vertico to provide context-sensitive
;; actions and quick access to commands based on the current selection, further
;; improving user efficiency and workflow within Emacs. Together, they create a
;; cohesive and powerful environment for managing completions and interactions.
(use-package embark
  ;; Embark is an Emacs package that acts like a context menu, allowing
  ;; users to perform context-sensitive actions on selected items
  ;; directly from the completion interface.
  :ensure t
  :commands (embark-act
             embark-dwim
             embark-export
             embark-collect
             embark-bindings
             embark-prefix-help-command)
  :bind
  (("C-." . embark-act)         ;; pick some comfortable binding
   ("C-;" . embark-dwim)        ;; good alternative: M-.
   ("C-h B" . embark-bindings)) ;; alternative for `describe-bindings'

  :init
  (setq prefix-help-command #'embark-prefix-help-command)

  :config
  ;; Hide the mode line of the Embark live/completions buffers
  (add-to-list 'display-buffer-alist
               '("\\`\\*Embark Collect \\(Live\\|Completions\\)\\*"
                 nil
                 (window-parameters (mode-line-format . none)))))

(use-package embark-consult
  :ensure t
  :hook
  (embark-collect-mode . consult-preview-at-point-mode))

;; Consult offers a suite of commands for efficient searching, previewing, and
;; interacting with buffers, file contents, and more, improving various tasks.
(use-package consult
  :ensure t
  :bind (;; C-c bindings in `mode-specific-map'
         ("C-c M-x" . consult-mode-command)
         ("C-c h" . consult-history)
         ("C-c k" . consult-kmacro)
         ("C-c m" . consult-man)
         ("C-c i" . consult-info)
         ([remap Info-search] . consult-info)
         ;; C-x bindings in `ctl-x-map'
         ("C-x M-:" . consult-complex-command)
         ("C-x b" . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x 5 b" . consult-buffer-other-frame)
         ("C-x t b" . consult-buffer-other-tab)
         ("C-x r b" . consult-bookmark)
         ("C-x p b" . consult-project-buffer)
         ;; Custom M-# bindings for fast register access
         ("M-#" . consult-register-load)
         ("M-'" . consult-register-store)
         ("C-M-#" . consult-register)
         ;; Other custom bindings
         ("M-y" . consult-yank-pop)
         ;; M-g bindings in `goto-map'
         ("M-g e" . consult-compile-error)
         ("M-g f" . consult-flymake)
         ("M-g g" . consult-goto-line)
         ("M-g M-g" . consult-goto-line)
         ("M-g o" . consult-outline)
         ("M-g m" . consult-mark)
         ("M-g k" . consult-global-mark)
         ("M-g i" . consult-imenu)
         ("M-g I" . consult-imenu-multi)
         ;; M-s bindings in `search-map'
         ("M-s d" . consult-find)
         ("M-s c" . consult-locate)
         ("M-s g" . consult-grep)
         ("M-s G" . consult-git-grep)
         ("M-s r" . consult-ripgrep)
         ("M-s l" . consult-line)
         ("M-s L" . consult-line-multi)
         ("M-s k" . consult-keep-lines)
         ("M-s u" . consult-focus-lines)
         ;; Isearch integration
         ("M-s e" . consult-isearch-history)
         :map isearch-mode-map
         ("M-e" . consult-isearch-history)
         ("M-s e" . consult-isearch-history)
         ("M-s l" . consult-line)
         ("M-s L" . consult-line-multi)
         ;; Minibuffer history
         :map minibuffer-local-map
         ("M-s" . consult-history)
         ("M-r" . consult-history))

  ;; Enable automatic preview at point in the *Completions* buffer.
  :hook (completion-list-mode . consult-preview-at-point-mode)

  :init
  ;; Optionally configure the register formatting. This improves the register
  (setq register-preview-delay 0.5
        register-preview-function #'consult-register-format)

  ;; Optionally tweak the register preview window.
  (advice-add #'register-preview :override #'consult-register-window)

  ;; Use Consult to select xref locations with preview
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)

  ;; Aggressive asynchronous that yield instantaneous results. (suitable for
  ;; high-performance systems.) Note: Minad, the author of Consult, does not
  ;; recommend aggressive values.
  ;; Read: https://github.com/minad/consult/discussions/951
  ;;
  ;; However, the author of minimal-emacs.d uses these parameters to achieve
  ;; immediate feedback from Consult.
  ;; (setq consult-async-input-debounce 0.02
  ;;       consult-async-input-throttle 0.05
  ;;       consult-async-refresh-delay 0.02)

  :config
  (consult-customize
   consult-theme :preview-key '(:debounce 0.2 any)
   consult-ripgrep consult-git-grep consult-grep
   consult-bookmark consult-recent-file consult-xref
   consult-source-bookmark consult-source-file-register
   consult-source-recent-file consult-source-project-recent-file
   ;; :preview-key "M-."
   :preview-key '(:debounce 0.4 any))
  (setq consult-narrow-key "<"))

;;;;;;;;;;;;;;;
;; UNDO/REDO ;;
;;;;;;;;;;;;;;;

;; The undo-fu package is a lightweight wrapper around Emacs' built-in undo
;; system, providing more convenient undo/redo functionality.
(use-package undo-fu
  :ensure t
  :commands (undo-fu-only-undo
             undo-fu-only-redo
             undo-fu-only-redo-all
             undo-fu-disable-checkpoint)
  :config
  (global-unset-key (kbd "C-z"))
  (global-set-key (kbd "C-z") 'undo-fu-only-undo)
  (global-set-key (kbd "C-S-z") 'undo-fu-only-redo))

;; The undo-fu-session package complements undo-fu by enabling the saving
;; and restoration of undo history across Emacs sessions, even after restarting.
(use-package undo-fu-session
  :ensure t
  :commands undo-fu-session-global-mode
  :hook (after-init . undo-fu-session-global-mode))


;;;;;;;;;;;
;; THEME ;;
;;;;;;;;;;;

;; With emacs.systemTheme (nix), nix-theme.el later swaps this for the
;; generated `nix-system' theme built from the desktop palette.

(use-package ef-themes
  :ensure t
  :init
  (ef-themes-take-over-modus-themes-mode 1)
  :config
  (modus-themes-load-theme 'ef-bio))


;;;;;;;;;;;;;;;;;
;; Easysession ;;
;;;;;;;;;;;;;;;;;

;; The easysession Emacs package is a session manager for Emacs that can persist
;; and restore file editing buffers, indirect buffers/clones, Dired buffers,
;; windows/splits, the built-in tab-bar (including tabs, their buffers, and
;; windows), and Emacs frames. It offers a convenient and effortless way to
;; manage Emacs editing sessions and utilizes built-in Emacs functions to
;; persist and restore frames.
(use-package easysession
  :ensure t
  :commands (easysession-switch-to
             easysession-save-as
             easysession-save-mode
             easysession-load-including-geometry)

  :custom
  (easysession-mode-line-misc-info t)  ; Display the session in the modeline
  (easysession-save-interval (* 10 60))  ; Save every 10 minutes

  :init
  ;; Key mappings
  (global-set-key (kbd "C-c ss") #'easysession-save)
  (global-set-key (kbd "C-c sl") #'easysession-switch-to)
  (global-set-key (kbd "C-c sL") #'easysession-switch-to-and-restore-geometry)
  (global-set-key (kbd "C-c sr") #'easysession-rename)
  (global-set-key (kbd "C-c sR") #'easysession-reset)
  (global-set-key (kbd "C-c sd") #'easysession-delete)

  (if (fboundp 'easysession-setup)
      ;; The `easysession-setup' function adds hooks:
      ;; - To enable automatic session loading during `emacs-startup-hook', or
      ;;   `server-after-make-frame-hook' when running in daemon mode.
      ;; - To automatically save the session at regular intervals, and when
      ;;   Emacs exits.
      (easysession-setup)
    ;; Legacy
    ;; The depth 102 and 103 have been added to to `add-hook' to ensure that the
    ;; session is loaded after all other packages. (Using 103/102 is
    ;; particularly useful for those using minimal-emacs.d, where some
    ;; optimizations restore `file-name-handler-alist` at depth 101 during
    ;; `emacs-startup-hook`.)
    (add-hook 'emacs-startup-hook #'easysession-load-including-geometry 102)
    (add-hook 'emacs-startup-hook #'easysession-save-mode 103)))

;;;;;;;;;;;;;;
;; MARKDOWN ;;
;;;;;;;;;;;;;;

;; The markdown-mode package provides a major mode for Emacs for syntax
;; highlighting, editing commands, and preview support for Markdown documents.
;; It supports core Markdown syntax as well as extensions like GitHub Flavored
;; Markdown (GFM).
(use-package markdown-mode
  :commands (gfm-mode
             gfm-view-mode
             markdown-mode
             markdown-view-mode)
  :mode (("\\.markdown\\'" . markdown-mode)
         ("\\.md\\'" . markdown-mode)
         ("README\\.md\\'" . gfm-mode))
  :bind
  (:map markdown-mode-map
        ("C-c C-e" . markdown-do)))

;; Automatically generate a table of contents when editing Markdown files


;; To insert a table of contents for the first time, run: M-x markdown-toc-generate-toc
;; To update an existing table of contents, run: M-x markdown-toc-generate-or-refresh-toc
;; To remove an existing table of contents, run: M-x markdown-toc-delete-toc
(use-package markdown-toc
  :ensure t
  :commands (markdown-toc-generate-toc
             markdown-toc-generate-or-refresh-toc
             markdown-toc-delete-toc
             markdown-toc--toc-already-present-p)
  :custom
  (markdown-toc-header-toc-title "**Table of Contents**"))



;;;;;;;;;;;;;;;;;;;;;
;; CODE FORMATTING ;;
;;;;;;;;;;;;;;;;;;;;;

;; Apheleia is an Emacs package designed to run code formatters (e.g., Shfmt,
;; Black and Prettier) asynchronously without disrupting the cursor position.
(use-package apheleia
  :ensure t
  :commands (apheleia-mode
             apheleia-global-mode)
  :hook ((prog-mode . apheleia-mode)))


;; The stripspace Emacs package provides stripspace-local-mode, a minor mode
;; that automatically removes trailing whitespace and blank lines at the end of
;; the buffer when saving.
(use-package stripspace
  :ensure t
  :commands stripspace-local-mode

  ;; Enable for prog-mode-hook, text-mode-hook, conf-mode-hook
  :hook ((prog-mode . stripspace-local-mode)
         (text-mode . stripspace-local-mode)
         (conf-mode . stripspace-local-mode))

  :custom
  ;; The `stripspace-only-if-initially-clean' option:
  ;; - nil to always delete trailing whitespace.
  ;; - Non-nil to only delete whitespace when the buffer is clean initially.
  ;; (The initial cleanliness check is performed when `stripspace-local-mode'
  ;; is enabled.)
  (stripspace-only-if-initially-clean nil)

  ;; Enabling `stripspace-restore-column' preserves the cursor's column position
  ;; even after stripping spaces. This is useful in scenarios where you add
  ;; extra spaces and then save the file. Although the spaces are removed in the
  ;; saved file, the cursor remains in the same position, ensuring a consistent
  ;; editing experience without affecting cursor placement.
  (stripspace-restore-column t))


;;;;;;;;;;;;;;
;; ORG-MODE ;;
;;;;;;;;;;;;;;

(use-package org
  :ensure t
  :commands (org-mode org-version)
  :mode
  ("\\.org\\'" . org-mode)
  :custom
  (org-hide-leading-stars t)
  (org-startup-indented t)
  (org-adapt-indentation nil)
  (org-edit-src-content-indentation 0)
  ;; (org-fontify-done-headline t)
  ;; (org-fontify-todo-headline t)
  ;; (org-fontify-whole-heading-line t)
  ;; (org-fontify-quote-and-verse-blocks t)
  (org-startup-truncated t)
  (org-return-follows-link t)
  (org-enforce-todo-dependencies t)
  (org-refile-targets
   '(("~/notes/todo/todo.org" :maxlevel . 2)))
  :config
  (setq org-capture-templates
        ;; Add entry to inbox
        '(("a" "Agenda / Calendar")
          ("aa" "Add an item to the agenda" entry
           (file+olp+datetree "~/notes/roam/20240912165402-agenda.org")
           "* TODO  %?\nSCHEDULED: %^{Time}t\n")

  	      ("p" "Planering")
  	      ("pd" "Planera dag" entry (file+olp+datetree "~/notes/planering.org")
  	       "\n* Entry %t\n%?")

  	      ("L" "Log")
  	      ("Lb" "Övningsjournal bas" entry (file+olp+datetree "~/notes/FrilansMappen/övning.org")
  	       "\n*  %<%H:%M>\n%?")


  	      ("Lh" "Log Habit Time" table-line
  	       (file "~/notes/roam/pages/rutin_tidslogg.org")
  	       "|%^{Habit name} | %U  |%^{Tid} | %^{Comment}")

          ("t" "Todo" entry (file+headline "~/notes/todo/inbox.org" "Tasks")
           "* TODO %?\n")

          ("l" "Transaktion - ledger")
          ("lm" "Transaction" plain (file "~/ledger/default.ledger")
           "%(org-read-date) Matvaror\n    Tillgångar:Swedbank:Privatkonto\n    Utgifter:Mat:Matvaror  SEK %^{Amount}"
           :empty-lines 1)))
  (setq org-agenda-files
        '("~/notes/roam/20240912165402-agenda.org"
          "~/notes/todo")))

(with-eval-after-load 'org-capture
  (add-to-list 'org-capture-templates
               '("s" "Sak att sälja" entry
                 (file+headline "~/Documents/forsaljning.org" "Saker att sälja")
                 "* FÖRBERED %^{Sak}
:PROPERTIES:
:KATEGORI: %^{Kategori|Elektronik|Kläder|Böcker|Möbler|Hem|Hobby|Övrigt}
:KANAL:    %^{Kanal|Tradera|Marketplace|Tradera+Marketplace}
:SÅLT_VIA:
:FORMAT:
:LEVERANS:
:SKICK:
:UTROP:
:FB_PRIS:
:MINPRIS:
:REFPRIS:
:SLUTPRIS:
:FRAKT_IN:
:FRAKT_UT:
:AVGIFT:
:VIKT:
:MÅTT:
:PLATS:    %^{Var ligger den?}
:SLUTDATUM:
:KÖPARE:
:KOLLI_ID:
:TRADERA_ANNONS:
:FB_ANNONS:
:END:
** Förberedelser
- [ ] Rengör / testa
- [ ] Samla tillbehör
- [ ] Kolla prisnivå (Tradera + Marketplace)
- [ ] Fota
- [ ] Väg och mät
** Annonstext
Rubrik:

Beskrivning:
- Skick:
- Medföljer:
- Fel/brister:
- Frakt / avhämtning:
** Logg
- %U Lagt till i listan
%?"
                 :empty-lines 1)))

(use-package org-tempo
  :after org
  :ensure nil)

(use-package org-roam
  :after org
  :init
  (setq org-directory "~/notes/" org-roam-directory
        (file-truename
         (file-name-concat org-directory "roam/")) org-attach-id-dir
        (expand-file-name "assets" org-roam-directory)
        org-roam-dailies-directory "journals/"
        org-roam-file-exclude-regexp "\\.git/.*\\|logseq/.*$")
  :config
  (setq org-roam-dailies-capture-templates
        '(("d" "default" entry "* %<%H:%M> %?" :target
           (file+head "%<%Y-%m-%d>.org" "#+title: %<%Y-%m-%d>\n"))))
  (org-roam-db-autosync-mode 1))

(use-package consult-org-roam
  :ensure t
  :after org-roam
  :config
  (consult-org-roam-mode 1))

(use-package autosync-magit
  :vc (:url "https://github.com/sbougerel/autosync-magit" :rev :newest))

(add-to-list 'safe-local-variable-values
             '(eval add-hook 'autosync-magit-after-merge-hook #'logseq-org-roam nil t))



;;;;;;;;;;;;;;;;;;
;; Auto upgrade ;;
;;;;;;;;;;;;;;;;;;

;; This automates the process of updating installed packages
(use-package auto-package-update
  :ensure t
  :custom
  ;; Set the number of days between automatic updates.
  ;; Here, packages will only be updated if at least 7 days have passed
  ;; since the last successful update.
  (auto-package-update-interval 7)

  ;; Suppress display of the *auto-package-update results* buffer after updates.
  ;; This keeps the user interface clean and avoids unnecessary interruptions.
  (auto-package-update-hide-results t)

  ;; Automatically delete old package versions after updates to reduce disk
  ;; usage and keep the package directory clean. This prevents the accumulation
  ;; of outdated files in Emacs’s package directory, which consume
  ;; unnecessary disk space over time.
  (auto-package-update-delete-old-versions t)

  ;; Uncomment the following line to enable a confirmation prompt
  ;; before applying updates. This can be useful if you want manual control.
  ;; (auto-package-update-prompt-before-update t)

  :config
  ;; Leave packages Nix installs (read-only store paths, e.g. yt, notmuch)
  ;; alone: "updating" one ends in deleting its store directory, which fails
  ;; and aborts the rest of post-init.el.
  ;; Same for :vc packages (git checkouts): the updater replaces them with an
  ;; archive copy or deletes them outright (buffer-to-pdf vanished that way),
  ;; and the failed require then aborts post-init.el, global keys included.
  ;; use-package's `:rev :newest' already tracks them.
  (dolist (p package-alist)
    (when (or (eq (package-desc-kind (cadr p)) 'vc)
              (not (file-in-directory-p (package-desc-dir (cadr p))
                                        package-user-dir)))
      (add-to-list 'auto-package-update-excluded-packages (car p))))

  ;; Not in the EXWM Emacs (exwm-session exports EXWM_SESSION; its --eval
  ;; runs only after init): updating there blocks the window manager and
  ;; swaps packages mid-session, and a broken update takes the session down.
  (unless (getenv "EXWM_SESSION")
    ;; Run package updates automatically at startup, but only if the
    ;; configured interval has elapsed.
    (auto-package-update-maybe)

    ;; Schedule a background update attempt daily at 10:00 AM. If Emacs is
    ;; running at that time, the update is triggered; otherwise it is
    ;; skipped for that day.
    (auto-package-update-at-time "10:00")))

;;;;;;;;;;;
;; Email ;;
;;;;;;;;;;;
;; Proton Mail through Bridge + mbsync + notmuch, only on hosts that import
;; homeManager.mail (programs/mail/). nix-mail.el sets notmuch-command,
;; sendmail-program (msmtp) and the address. Explicit .el: never a stale .elc.
(load "~/.emacs.d/nix-mail.el" t)

(defun my-notmuch-sync ()
  "Run the mail-sync user service in the background, then refresh notmuch buffers."
  (interactive)
  (message "mail-sync started")
  (make-process
   :name "mail-sync" :noquery t :buffer " *mail-sync*"
   :command '("systemctl" "--user" "start" "mail-sync.service")
   :sentinel (lambda (proc _event)
               (unless (process-live-p proc)
                 (notmuch-refresh-all-buffers)
                 (message "mail-sync %s"
                          (if (zerop (process-exit-status proc))
                              "done"
                            "failed, see journalctl --user -u mail-sync"))))))

(defun my-notmuch-toggle-deleted ()
  "Toggle the deleted tag on the thread or message at point, then move on."
  (interactive)
  (let* ((tree (derived-mode-p 'notmuch-tree-mode))
         (tags (if tree (notmuch-tree-get-tags) (notmuch-search-get-tags)))
         (change (if (member "deleted" tags)
                     '("-deleted")
                   '("+deleted" "-inbox" "-unread"))))
    (if tree
        (progn (notmuch-tree-tag change) (notmuch-tree-next-matching-message))
      (notmuch-search-tag change)
      (notmuch-search-next-thread))))

;; Installed via Home Manager (notmuch.el from nixpkgs), hence :ensure nil + :if.
(use-package notmuch
  :ensure nil
  :if (locate-library "notmuch")
  :commands (notmuch notmuch-search notmuch-mua-new-mail)
  :init
  (unless (string-prefix-p "/nix/store/" (locate-library "notmuch"))
    (display-warning 'mail "An ELPA notmuch shadows the Nix one: M-x package-delete notmuch"))
  (setq mail-user-agent 'notmuch-user-agent
        send-mail-function #'sendmail-send-it
        message-sendmail-envelope-from 'header)
  :custom
  (notmuch-show-logo nil)
  (notmuch-search-oldest-first nil)
  (notmuch-archive-tags '("-inbox" "-unread"))
  ;; Bridge files sent mail in Sent itself; mbsync pulls it back.
  (notmuch-fcc-dirs nil)
  ;; ~/Mail/drafts: local only, mail-move never uploads it.
  (notmuch-draft-folder "drafts")
  (message-kill-buffer-on-exit t)
  (notmuch-saved-searches
   '((:name "inbox"   :query "tag:inbox" :key "i")
     (:name "unread"  :query "tag:inbox and tag:unread" :key "u")
     (:name "flagged" :query "tag:flagged" :key "f")
     (:name "sent"    :query "tag:sent" :key "s")
     (:name "drafts"  :query "tag:draft" :key "d")
     (:name "spam"    :query "tag:spam" :key "S")
     (:name "trash"   :query "tag:deleted" :key "D")))
  ;; `k' then a key, in every notmuch view.
  (notmuch-tagging-keys
   '(("a" notmuch-archive-tags "Archive")
     ("d" ("+deleted" "-inbox" "-unread") "Delete")
     ("s" ("+spam" "-inbox" "-unread") "Spam")
     ("f" ("+flagged") "Flag")
     ("u" ("+unread") "Mark unread")))
  :config
  (keymap-set notmuch-common-keymap
              "<remap> <notmuch-poll-and-refresh-this-buffer>" #'my-notmuch-sync)
  (keymap-set notmuch-search-mode-map "d" #'my-notmuch-toggle-deleted)
  (keymap-set notmuch-tree-mode-map "d" #'my-notmuch-toggle-deleted))

;;;;;;;;;;;;;;
;; TERMINAL ;;
;;;;;;;;;;;;;;

(use-package vterm
  :ensure nil ;; from nix (programs/emacs/emacs.nix): prebuilt vterm-module
  :commands (vterm vterm-other-window)
  :bind
  ("C-c t" . vterm))

;;;;;;;;;;;
;; PDF   ;;
;;;;;;;;;;;

(use-package pdf-tools
  :ensure nil ;; from nix (programs/emacs/emacs.nix): prebuilt epdfinfo
  :mode ("\\.pdf\\'" . pdf-view-mode)
  :magic ("%PDF" . pdf-view-mode)
  :config
  (pdf-tools-install :no-query))

(use-package buffer-to-pdf
  :vc (:url "https://github.com/protesilaos/buffer-to-pdf" :rev :newest)
  :config
  (setq buffer-to-pdf-directory (expand-file-name "~/notes/pdf/")))

;;;;;;;;;;
;; ;;
;;;;;;;;;;

(use-package buffer-terminator
  :ensure t
  :custom
  ;; Enable/Disable verbose mode to log buffer cleanup events
  (buffer-terminator-verbose nil)

  ;; Set the inactivity timeout (in seconds) after which buffers are considered
  ;; inactive (default is 30 minutes):
  (buffer-terminator-inactivity-timeout (* 30 60)) ; 30 minutes

  ;; Define how frequently the cleanup process should run (default is every 10
  ;; minutes):
  (buffer-terminator-interval (* 10 60)) ; 10 minutes

  :config
  (buffer-terminator-mode 1))


;; Helpful is an alternative to the built-in Emacs help that provides much more
;; contextual information.
(use-package helpful
  :ensure t
  :commands (helpful-callable
             helpful-variable
             helpful-key
             helpful-command
             helpful-at-point
             helpful-function)
  :bind
  ([remap describe-command] . helpful-command)
  ([remap describe-function] . helpful-callable)
  ([remap describe-key] . helpful-key)
  ([remap describe-symbol] . helpful-symbol)
  ([remap describe-variable] . helpful-variable)
  :custom
  (helpful-max-buffers 7))



(use-package avy
  :ensure t
  :commands (avy-goto-char
             avy-goto-char-2
             avy-next)
  :init
  (global-set-key (kbd "C-'") 'avy-goto-char-2)
  (with-eval-after-load 'org
    (define-key org-mode-map (kbd "C-'") #'avy-goto-char-2)))


;; Enables automatic indentation of code while typing
(use-package aggressive-indent
  :ensure t
  :commands aggressive-indent-mode
  :hook
  (emacs-lisp-mode . aggressive-indent-mode))

;;; Enable automatic insertion and management of matching pairs of characters
;;; (e.g., (), {}, "") globally using `electric-pair-mode'.
(use-package elec-pair
  :ensure nil
  :commands (electric-pair-mode
             electric-pair-local-mode
             electric-pair-delete-pair)
  :hook
  ;; Do not automatically insert <> in org files for org-tempo
  (after-init . electric-pair-mode)
  (org-mode . (lambda ()
                (setq-local electric-pair-inhibit-predicate
                            (lambda (c)
                              (if (char-equal c ?<) t
                                (electric-pair-default-inhibit c)))))))

;; Highlights function and variable definitions in Emacs Lisp mode
(use-package highlight-defined
  :ensure t
  :commands highlight-defined-mode
  :hook
  (emacs-lisp-mode . highlight-defined-mode))

;; Prevent parenthesis imbalance
(use-package paredit
  :ensure t
  :commands paredit-mode
  :hook
  (emacs-lisp-mode . paredit-mode)
  :config
  (define-key paredit-mode-map (kbd "RET") nil))


;; Displays visible indicators for page breaks
(use-package page-break-lines
  :ensure t
  :commands (page-break-lines-mode
             global-page-break-lines-mode)
  :hook
  (emacs-lisp-mode . page-break-lines-mode))

;; Provides functions to find references to functions, macros, variables,
;; special forms, and symbols in Emacs Lisp
(use-package elisp-refs
  :ensure t
  :commands (elisp-refs-function
             elisp-refs-macro
             elisp-refs-variable
             elisp-refs-special
             elisp-refs-symbol))


;; Configure the `tab-bar-show` variable to 1 to display the tab bar exclusively
;; when multiple tabs are open:
(setopt tab-bar-show 1)

;; Default font size and weight. The family is DejaVu Sans Mono unless
;; nix-theme.el (below) sets the theme's font.
(set-face-attribute 'default nil
                    :height 130 :weight 'normal :family "DejaVu Sans Mono")

;; opacity and font family (generated by nix from config.theme, see emacs.nix).
;; Explicit .el: a .elc compile-angel left behind would always win (store mtimes are 1970).
(load "~/.emacs.d/nix-theme.el")


(use-package persist-text-scale
  :commands (persist-text-scale-mode
             persist-text-scale-restore)

  :hook (after-init . persist-text-scale-mode)

  :custom
  (text-scale-mode-step 1.07))

;;;;;;;;;;;;;;;;;;;;;;;;;
;; Tree-sitter and LSP ;;
;;;;;;;;;;;;;;;;;;;;;;;;;
;; Grammars come from nix (treesit-grammars in programs/emacs/emacs.nix).
;; Remap to the tree-sitter mode only where its grammar is actually there.
(when (and (fboundp 'treesit-available-p) (treesit-available-p))
  (dolist (m '((python-mode  python-ts-mode . python)
               (sh-mode      bash-ts-mode   . bash)
               (js-json-mode json-ts-mode   . json)))
    (when (treesit-language-available-p (cddr m))
      (add-to-list 'major-mode-remap-alist (cons (car m) (cadr m))))))

;; Built-in LSP client. nixd comes with devTools (desktops only), so only
;; start it where it's installed.
(use-package eglot
  :ensure nil
  :hook (nix-mode . my-eglot-ensure-nixd)
  :config
  (add-to-list 'eglot-server-programs '(nix-mode . ("nixd"))))

(defun my-eglot-ensure-nixd ()
  "Start eglot with nixd in this buffer if nixd is on PATH."
  (when (executable-find "nixd")
    (eglot-ensure)))

;; An Emacs major mode for editing Nix expressions.
(use-package nix-mode
  :ensure nil ;; installed via nixos
  :mode "\\.nix\\'"
  :config
  (define-key nix-mode-map (kbd "C-c C-f") 'nix-format-buffer))

;; YouTube subscriptions, played in mpv or VLC (github:erik-sundin-git/emacs-yt).
;; Installed via Home Manager (homeManager.emacsYoutube) only on some hosts, hence :if.
(use-package yt
  :ensure nil
  :if (locate-library "yt")
  :commands (yt yt-subscriptions yt-login yt-search yt-channels yt-play-url yt-doctor
             yt-subscribe yt-unsubscribe yt-history)
  :custom
  (yt-player-youtube-history t)
  ;; t s in the feed shows them when wanted.
  (yt-feed-hide-shorts t)
  ;; YouTube links in mail, org and help buffers play in yt; C-u opens the browser.
  :init
  (yt-url-handler-mode 1)
  ;; org-store-link in a yt buffer links to the video at point.
  (with-eval-after-load 'ol (require 'yt-org))
  :bind-keymap ("C-c y" . yt-map))

;; RSS: elfeed, with the feeds and their tags listed in ~/notes/elfeed.org
;; (elfeed-org: a heading tagged :elfeed:, feed URLs as subheadings, org
;; tags become elfeed tags). The database lives in var/ like other state.
(use-package elfeed
  :ensure t
  :commands elfeed
  :custom
  (elfeed-db-directory (expand-file-name "elfeed" user-emacs-directory))
  (elfeed-search-filter "@2-weeks-ago +unread")
  :config
  ;; The Race has a single feed for every series; keep only Formula 1. Other
  ;; posts arrive read and tagged `skip', so the +unread view never shows them
  ;; (+skip lists them).
  (add-hook 'elfeed-new-entry-hook
            (elfeed-make-tagger :feed-url "the-race\\.com"
                                :categories '(not "^Formula 1$")
                                :add 'skip
                                :remove 'unread))
  ;; Fetch on opening: the search buffer is otherwise as old as the last run.
  (add-hook 'elfeed-search-mode-hook #'elfeed-update))

(use-package elfeed-org
  :ensure t
  :after elfeed
  :custom
  (rmh-elfeed-org-files (list (expand-file-name "elfeed.org" org-directory)))
  :config
  (elfeed-org))

(use-package ledger-mode
  :ensure nil
  :mode "\\.ledger\\'"
  :custom
  (ledger-reports
   '(("bal" "%(binary) -f %(ledger-file) bal")
     ("reg" "%(binary) -f %(ledger-file) reg")
     ("payee" "%(binary) -f %(ledger-file) reg @%(payee)")
     ("account" "%(binary) -f %(ledger-file) reg %(account)"))))


(which-key-mode t)
;;;;;;;;;;;;;;;;;;;;;;;;
;; Global keybindings ;;
;;;;;;;;;;;;;;;;;;;;;;;;
(use-package general
  :ensure t)

(general-create-definer my-leader-def
  :prefix "C-ö")

(global-set-key (kbd "M-o")  'other-window)
(global-set-key (kbd "C-x .") 'recentf)


(which-key-add-key-based-replacements
  "C-ö r" "Roam"
  "C-ö r d" "dailies"
  "C-ö e" "Eval"
  "C-ö o" "open")
(my-leader-def
  "C-x" 'org-capture
  "w" '(:ignore t :which-key "windows")
  "w s" 'window-swap-states
  "o a" '("Org Agenda" . org-agenda)

  "r f" 'org-roam-node-find
  "r i" 'org-roam-node-insert
  "r d t" 'org-roam-dailies-find-today
  "r d f" 'org-roam-dailies-capture-today

  "e" '(:ignore t :which-key "eval")
  "e r" 'eval-region

  "f" '("Feeds" . elfeed))

;; Org-only: these shadow nothing global under C-ö (d/p are free there).
(my-leader-def
  :keymaps 'org-mode-map
  "d" 'org-do-demote
  "p" 'org-do-promote)

;; Only where notmuch is installed (homeManager.mail).
(when (fboundp 'notmuch)
  (my-leader-def "m" '("Mail" . notmuch)))
