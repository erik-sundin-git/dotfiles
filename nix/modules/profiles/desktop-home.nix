{ inputs, ... }:
{
  # erik's HM layer for hosts with a screen, added by commonDesktop. What also
  # works headless stays in commonHome; X11-only setup is in xSession (the X
  # stacks import it).
  flake.modules.homeManager.desktopHome =
    { lib, isLaptop, ... }:
    {
      imports = with inputs.self.modules.homeManager; [
        firefox
        vnc
      ];

      services.poweralertd.enable = lib.mkDefault isLaptop;
    };
}
