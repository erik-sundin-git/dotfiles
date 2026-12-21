{
  inputs,
  ...
}:
{
  # erik's HM base on every host, servers included, so only what works
  # headless. Desktop-only bits are in desktopHome (added by commonDesktop).
  flake.modules.homeManager.commonHome =
    {
      config,
      lib,
      ...
    }:
    let
      isLaptop = config.systemConstants.system.type == "laptop";
    in
    {
      imports = with inputs.self.modules; [
        generic.systemConstants
        generic.theme # UI modules read config.theme but don't import it themselves
        homeManager.stylix # inert unless selectedTheme = "stylix"
        homeManager.emacs
        homeManager.bash
        homeManager.starship
        homeManager.nh
        homeManager.ssh
        homeManager.git
      ];
      _module.args.isLaptop = isLaptop;

      home.homeDirectory = "/home/${config.home.username}";
      home.stateVersion = lib.mkDefault "25.11";
      home.username = config.systemConstants.userName;

      programs.home-manager.enable = true;

      home.activation.printSystemType = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        echo -e "\033[33mRebuilt system using profile: ${config.systemConstants.system.type}\033[0m"
      '';

    };
}
