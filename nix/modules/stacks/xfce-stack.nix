{ inputs, ... }:
{
  flake.installer.stacks.xfceStack = {
    label = "XFCE (X11)";
    order = 40;
    session = "x11";
  };

  flake.modules.nixos.xfceStack =
    { ... }:
    {
      imports = [ inputs.self.modules.nixos.xfce ];
      # The display manager holds the session
      memory.earlyoomAvoid = [ "lightdm" ];
      home-manager.sharedModules = [
        inputs.self.modules.homeManager.xfceStack
      ];
    };

  flake.modules.homeManager.xfceStack =
    { ... }:
    {
      imports = with inputs.self.modules.homeManager; [
        xfce
        xSession
        alacritty
        gtk
      ];
    };
}
