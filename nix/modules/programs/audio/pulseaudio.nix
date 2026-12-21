{ inputs, ... }:
{
  flake.modules.nixos.pulseaudio =
    { pkgs, ... }:
    {
      services.pulseaudio = {
        enable = true;
        package = pkgs.pulseaudioFull;
      };
      home-manager.sharedModules = [ inputs.self.modules.homeManager.audio ];
      # Killing it drops every stream and the default device choice
      memory.earlyoomAvoid = [ "pulseaudio" ];
    };
}
