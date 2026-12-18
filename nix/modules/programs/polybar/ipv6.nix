{ ... }:
{
  flake.modules.homeManager.polybar =
    {
      config,
      lib,
      pkgs,
      mkPolybarScript,
      ...
    }:
    let
      c = config.theme;
      script = lib.getExe (
        pkgs.writeShellApplication {
          name = "polybar-ipv6";
          runtimeInputs = [
            pkgs.iproute2
            pkgs.gawk
          ];
          # Probes may fail (no route, no wifi); never abort before printing a status.
          bashOptions = [ ];
          text = ''
            addr=$(ip -6 addr show scope global | awk '/inet6/{print $2; exit}')
            if [ -n "$addr" ]; then
              if [ -f "$XDG_RUNTIME_DIR/polybar_ipv6_mode" ]; then
                echo "%{F${c.green}}$addr%{F-}"
              else
                echo "%{F${c.green}}IPV6%{F-}"
              fi
            else
              echo "IPV6"
            fi
          '';
        }
      );
      toggle = "[ -f \"$XDG_RUNTIME_DIR/polybar_ipv6_mode\" ] && rm \"$XDG_RUNTIME_DIR/polybar_ipv6_mode\" || touch \"$XDG_RUNTIME_DIR/polybar_ipv6_mode\"";
    in
    {
      services.polybar.settings."module/ipv6" = mkPolybarScript {
        exec = script;
        clickLeft = toggle;
      };
    };
}
