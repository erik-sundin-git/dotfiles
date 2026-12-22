{ ... }:
{
  # `home-deploy <name> [nix args]`: build and activate the standalone Home
  # Manager config homeConfigurations.<name> on the ssh host <name> (vps,
  # hosts/vps/vps.nix). Evaluated here, where the repo is git-crypt-unlocked;
  # only the .drv files are copied over, and the remote daemon builds them,
  # fetching from the binary caches itself. Like `rebuild remote`, this needs
  # no trusted user there: an untrusted user may add and build derivations.
  # Files HM would replace (Debian's .bashrc, .profile) are kept as *.backup.
  flake.modules.homeManager.nh =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      flakeDir = toString config.programs.nh.flake;
    in
    {
      home.packages = [
        (pkgs.writeShellApplication {
          name = "home-deploy";
          runtimeInputs = [
            pkgs.git
            pkgs.coreutils
            pkgs.openssh
          ];
          text = ''
            if [[ $# -lt 1 ]]; then
              echo "usage: home-deploy <name> [nix args]" >&2
              exit 2
            fi
            name=$1
            shift
            dir=${lib.escapeShellArg flakeDir}

            timeout 5 git -C "$dir" fetch --quiet 2>/dev/null || true
            if [[ "$(git -C "$dir" branch --show-current 2>/dev/null)" == main ]]; then
              behind=$(git -C "$dir" rev-list --count main..origin/main 2>/dev/null || echo 0)
              if [[ "$behind" -gt 0 ]]; then
                echo "home-deploy: warning: local main is $behind commit(s) behind origin/main" >&2
              fi
            fi

            echo "home-deploy: evaluating homeConfigurations.$name..." >&2
            drv=$(nix eval --raw "$@" "$dir#homeConfigurations.$name.activationPackage.drvPath")

            echo "home-deploy: copying derivations to $name..." >&2
            nix copy --derivation --to "ssh-ng://$name" "$drv"

            echo "home-deploy: building on $name..." >&2
            # shellcheck disable=SC2029 # expanded here on purpose
            out=$(ssh "$name" "nix build --no-link --print-out-paths '$drv^out'")

            echo "home-deploy: activating $out on $name..." >&2
            # shellcheck disable=SC2029
            ssh "$name" "HOME_MANAGER_BACKUP_EXT=backup '$out/activate'"
          '';
        })
      ];
    };
}
