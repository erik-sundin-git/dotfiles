# Documentation

Human-facing guides to this repo: for the owner coming back months later, or a visitor who wants to learn from the setup. The [root README](../README.md) is the overview and quick start.

## Guides

| Guide | What it covers |
|-------|----------------|
| [Architecture](architecture.md) | How the flake is put together: dendritic modules, the layers from base system to host, the folder map, injected module arguments, custom packages. |
| [Hosts and installing](hosts-and-installing.md) | The machines and what makes each one different, installing from the live ISO, adding a host by hand. |
| [Desktop](desktop.md) | The window manager stacks (SwayFX, EXWM, i3, XFCE), the bar, the shared keybindings, themes, desktop apps. |
| [Operations](operations.md) | Day to day: rebuilding, updates, checks and CI, secrets, troubleshooting. |
| [Using it without the key](forking.md) | For outsiders: why a clone doesn't evaluate, the stubs, borrowing modules, forking it for your own machines. |

## Where else to look

**Guidance for coding agents.** These are written for Codex and Claude Code, so they are terse and rule-shaped, but they are kept accurate:

- [AGENTS.md](../AGENTS.md): shared guidance: the hosts, commands, the dendritic layout, conventions and settled decisions, secrets rules.
- [CLAUDE.md](../CLAUDE.md): Claude-specific detail on top of AGENTS.md: the `.claude/` setup, the layering, gotchas.

**Skills** in [.claude/skills/](../.claude/skills/), step-by-step recipes for common changes:

- [add-bind](../.claude/skills/add-bind/SKILL.md): add, change or remove a keybinding, a bind mode or a bind's help text.
- [add-host](../.claude/skills/add-host/SKILL.md): add a host to the flake by hand, without the ISO.
- [add-package](../.claude/skills/add-package/SKILL.md): add a package (from nixpkgs, or a custom .deb/AppImage) to a host or shared module.
- [add-secret](../.claude/skills/add-secret/SKILL.md): store private data or a secret, choosing between git-crypt and sops-nix.
- [add-theme](../.claude/skills/add-theme/SKILL.md): add a desktop color theme, or change a theme's palette or style knobs.
- [change-theme](../.claude/skills/change-theme/SKILL.md): switch a host to another theme, or turn the OLED variant on or off.
- [exwm-i3](../.claude/skills/exwm-i3/SKILL.md): the EXWM (Emacs as X window manager) and i3 stacks.
- [install-host](../.claude/skills/install-host/SKILL.md): installing with the live ISO and the `install-host` TUI, and changing or testing the installer.
- [mail](../.claude/skills/mail/SKILL.md): the Proton mail setup (Bridge, mbsync, notmuch, mail-move) read in Emacs.

**Agents and commands** in [.claude/agents/](../.claude/agents/) (`module-auditor`, a read-only module review; `nix-eval-debugger`, which traces a failing eval) and [.claude/commands/check.md](../.claude/commands/check.md) (`/check`, CI's eval run locally).

**The code itself.** Module-level detail (why an option is set, what a workaround is for) lives in each file's header comment, next to the code it describes. The docs here explain how things fit together and point at those files rather than repeat them.

## Keeping docs current

- Describe how and why, and link to the code instead of copying values (option values, package lists, version numbers) that will drift.
- When you move or rename a file, update the links to it.
- `checks.docs-links` ([nix/modules/nix/flake/lint.nix](../nix/modules/nix/flake/lint.nix), running [nix/tools/check-doc-links.sh](../nix/tools/check-doc-links.sh)) enforces that: it fails on any relative link in `README.md`, `AGENTS.md`, `CLAUDE.md`, `docs/` or `.claude/` whose target doesn't exist. CI builds it with the other lint checks; locally run `nix build .#checks.x86_64-linux.docs-links`, or the script directly: `nix/tools/check-doc-links.sh`.
