{ lib, ... }:
let
  root = ../../../..;
  fs = lib.fileset;
  shellFiles = fs.unions [
    (fs.fileFilter (f: f.hasExt "sh") (root + "/nix/assets"))
    (fs.fileFilter (f: f.hasExt "sh") (root + "/nix/tools"))
    (fs.fileFilter (f: f.hasExt "sh") (root + "/.claude"))
    (fs.fileFilter (f: f.hasExt "sh") (root + "/.github/ci"))
    # tolerate the hooks not existing (yet)
    (fs.maybeMissing (root + "/.githooks"))
  ];
in
{
  # Build checks: `nix flake check --no-build` skips them, so CI builds them
  # explicitly. (No nixfmt check: the keybinding tables are aligned by hand on
  # purpose; `nix fmt` only touches files that are already clean.)
  perSystem =
    { pkgs, config, ... }:
    {
      # writeShellApplication runs shellcheck at build time, so building these
      # is the lint for their scripts
      checks.scripts = pkgs.linkFarmFromDrvs "scripts" (
        with config.packages;
        [
          update-debs
          update-extensions
          claude-usage
          codex-usage
          bokio
        ]
      );

      # Unused bindings in every nix file (modules, packages, ...)
      checks.deadnix =
        pkgs.runCommand "deadnix"
          {
            nativeBuildInputs = [ pkgs.deadnix ];
            src = fs.toSource {
              inherit root;
              fileset = fs.difference (fs.fileFilter (f: f.hasExt "nix") (root + "/nix")) (
                fs.maybeMissing (root + "/nix/secrets")
              );
            };
          }
          ''
            deadnix --fail "$src/nix"
            touch $out
          '';

      # Dry-run/cap/.no-move/exclusion behaviour of mail-move on a fake maildir
      checks.mail-move =
        pkgs.runCommand "mail-move-test"
          {
            nativeBuildInputs = with pkgs; [
              notmuch
              util-linux
              gnused
              findutils
              gnugrep
            ];
          }
          ''
            bash ${root + "/nix/tools/tests/test-mail-move.sh"} ${root + "/nix/assets/mail/mail-move.sh"}
            touch $out
          '';

      # Relative links in README.md, AGENTS.md, CLAUDE.md, docs/ and .claude/
      # point at files that exist. Runs on the whole flake source, since a
      # link may point anywhere in the repo.
      checks.docs-links = pkgs.runCommand "docs-links" { } ''
        bash ${root + "/nix/tools/check-doc-links.sh"} ${root}
        touch $out
      '';

      checks.shellcheck =
        pkgs.runCommand "shellcheck"
          {
            nativeBuildInputs = [
              pkgs.shellcheck
              pkgs.findutils
            ];
            src = fs.toSource {
              inherit root;
              fileset = shellFiles;
            };
          }
          ''
            cd "$src"
            find . -type f \( -name '*.sh' -o -path './.githooks/*' \) -print0 \
              | xargs -0 --no-run-if-empty shellcheck
            touch $out
          '';
    };
}
