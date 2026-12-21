{ ... }:
{
  # `ssh <host>` for every entry in the LAN inventory (nix/secrets/hosts.nix)
  flake.modules.homeManager.ssh =
    { config, lib, ... }:
    {
      # gnome-keyring's gcr ssh agent, when nothing else set an agent
      programs.bash.initExtra = ''
        if [ -z "$SSH_AUTH_SOCK" ] && [ -S "$XDG_RUNTIME_DIR/gcr/ssh" ]; then
          export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
        fi
      '';

      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings =
          lib.mapAttrs (_: h: {
            HostName = h.ip;
            User = h.user;
          }) config.systemConstants.network.hosts
          # `rebuild remote` builds here (homeManager.nh): the VPS's
          # unprivileged nixbuilder user, with a key of its own
          # (~/.ssh/vps-builder, not in the repo). Its nix-daemon signs the
          # results with vps-1 (nixos.nixDaemon trusts that key). Only when the
          # inventory has a vps, so a fork without one needs no edit here.
          // lib.optionalAttrs (config.systemConstants.network.hosts ? vps) {
            vps-builder = {
              HostName = config.systemConstants.network.hosts.vps.ip;
              User = "nixbuilder";
              IdentityFile = "~/.ssh/vps-builder";
              IdentitiesOnly = "yes";
            };
          }
          // {
            # Defaults for every host. The connection sharing means a second
            # ssh to a host reuses the first; anything that must use its own
            # key passes -o ControlPath=none (gtnh-backup does).
            "*" = {
              AddKeysToAgent = "yes";
              ServerAliveInterval = 60;
              ServerAliveCountMax = 3;
              ControlMaster = "auto";
              ControlPath = "~/.ssh/cm-%C";
              ControlPersist = "10m";
            };
          };
      };
    };
}
