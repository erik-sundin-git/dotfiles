{
  inputs,
  ...
}:
{
  # The headless shell layer that needs neither NixOS nor a desktop: commonHome
  # builds on it, and the standalone vps home (hosts/vps/vps.nix) uses it alone.
  flake.modules.homeManager.shellHome =
    {
      config,
      lib,
      ...
    }:
    {
      imports = with inputs.self.modules; [
        generic.systemConstants
        generic.theme # UI modules read config.theme but don't import it themselves
        homeManager.bash
        homeManager.starship
        homeManager.git
      ];
      _module.args.isLaptop = config.systemConstants.system.type == "laptop";

      home.homeDirectory = "/home/${config.home.username}";
      home.stateVersion = lib.mkDefault "25.11";
      home.username = config.systemConstants.userName;

      programs.home-manager.enable = true;
    };
}
