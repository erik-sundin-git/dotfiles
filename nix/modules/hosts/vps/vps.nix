{ inputs, ... }:
{
  # vps (Contabo, Debian 13) is not a NixOS host and not a den host: only
  # erik's home there is managed, as a standalone Home Manager config. The
  # system side (nix daemon, nixbuilder, /etc/nix) stays outside the flake.
  # Evaluated on a NixOS host with the unlocked repo, built and activated on
  # the VPS by `home-deploy vps` (nix/modules/nix/nh/home-deploy.nix); the VPS
  # has no checkout and no git-crypt key. checks.home-vps (./check.nix)
  # keeps it evaluating in CI.
  flake.homeConfigurations.vps = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
    modules = with inputs.self.modules; [
      generic.nixpkgsOverlays
      homeManager.shellHome
      homeManager.claudeCode
      {
        systemConstants.system = {
          host = "vps";
          type = "server";
        };
        # Not NixOS: XDG_DATA_DIRS, the nix profile in the session, terminfo
        targets.genericLinux.enable = true;
        # Files HM would replace (Debian's .bashrc, .profile) are kept
        home.backupFileExtension = "backup";
        # The release this home was first activated with; never change it
        home.stateVersion = "26.11";
      }
    ];
  };
}
