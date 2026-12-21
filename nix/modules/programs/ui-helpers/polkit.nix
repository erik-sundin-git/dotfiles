{ ... }:
{
  flake.modules.homeManager.uiHelpers =
    { pkgs, ... }:
    {
      # Polkit authentication agent as a user service bound to the session
      # target. Without one, polkit prompts (udisks mounts, flatpak, GUI
      # privilege requests) fail silently on sway, i3 and EXWM.
      _module.args.mkPolkitAgent = target: {
        Unit = {
          Description = "polkit-gnome authentication agent";
          PartOf = [ target ];
          After = [ target ];
        };
        Service = {
          ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
          Restart = "on-failure";
        };
        Install.WantedBy = [ target ];
      };
    };
}
