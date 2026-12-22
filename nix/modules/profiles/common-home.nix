{
  inputs,
  ...
}:
{
  # erik's HM base on every NixOS host, servers included, so only what works
  # headless: shellHome (profiles/shell-home.nix) plus the rest. Desktop-only
  # bits are in desktopHome (added by commonDesktop).
  flake.modules.homeManager.commonHome =
    {
      config,
      lib,
      ...
    }:
    {
      imports = with inputs.self.modules.homeManager; [
        shellHome
        stylix # inert unless selectedTheme = "stylix"
        emacs
        nh
        ssh
      ];

      home.activation.printSystemType = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        echo -e "\033[33mRebuilt system using profile: ${config.systemConstants.system.type}\033[0m"
      '';
    };
}
