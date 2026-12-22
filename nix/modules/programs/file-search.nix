{ ... }:
{
  # file-search, the picker behind mod+Shift+d (the bind is in
  # swayBindingsData): fd lists the files under ~, fuzzel matches them fzf
  # style (a subsequence like "dotcl" finds dotfiles/CLAUDE.md), and the pick
  # opens with xdg-open. Hidden files and anything a .gitignore covers are
  # left out, which keeps ~/.local, ~/.cargo and build trees off the list.
  # Under X (i3, EXWM) it falls back to dmenu, which matches substrings only.
  # Added to every desktop by commonDesktop.
  flake.modules.homeManager.fileSearch =
    { pkgs, ... }:
    let
      file-search = pkgs.writeShellApplication {
        name = "file-search";
        runtimeInputs = with pkgs; [
          fd
          fuzzel
          dmenu
          xdg-utils
        ];
        text = ''
          cd "$HOME"

          menu() {
            if [ -n "''${WAYLAND_DISPLAY:-}" ]; then
              fuzzel --dmenu --match-mode fzf --counter --only-match \
                --no-run-if-empty --width 80 --prompt "File: "
            else
              dmenu -i -l 15 -p "File:"
            fi
          }

          # Paths relative to ~ keep the list readable; Mail is ~40k
          # maildir files nobody opens by name
          choice=$(fd --type f --exclude Mail --exclude node_modules . \
            | menu) || exit 0
          [ -n "$choice" ] || exit 0

          xdg-open "$HOME/$choice" >/dev/null 2>&1 &
        '';
      };
    in
    {
      home.packages = [ file-search ];
    };
}
