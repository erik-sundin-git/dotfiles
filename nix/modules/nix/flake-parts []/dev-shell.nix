{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      # `nix develop`: the tools CI and the hooks use, and pytest for install-host
      devShells.default = pkgs.mkShell {
        packages = with pkgs; [
          nixfmt
          deadnix
          shellcheck
          nixd
          sops
          ssh-to-age
          git-crypt
          (python3.withPackages (ps: [
            ps.urwid
            ps.pytest
          ]))
        ];
      };

      # `nix fmt`: nixfmt only where the committed file is already clean
      formatter = pkgs.writeShellApplication {
        name = "nixfmt-if-clean";
        runtimeInputs = with pkgs; [
          nixfmt
          git
          findutils
          coreutils
        ];
        text = builtins.readFile ../../../assets/nixfmt-if-clean.sh;
      };
    };
}
