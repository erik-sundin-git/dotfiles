# nixos.hxEdit: Line 6 HX Edit for the HX Stomp, run in Wine through a USB
# bridge (nix/packages/hx-edit). The Windows installer has to be downloaded by
# hand from line6.com; the first `hx-edit` picks it up from ~/Downloads.
# Don't update the pedal's firmware through it.
{
  flake.modules.nixos.hxEdit =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [ local.hx-edit ];
      # Stand-ins for Arial and Verdana, see hx-edit.sh
      fonts.packages = with pkgs; [
        dejavu_fonts
        liberation_ttf
      ];
      # USB access for the seat user
      services.udev.packages = with pkgs; [ local.hx-edit ];
    };
}
