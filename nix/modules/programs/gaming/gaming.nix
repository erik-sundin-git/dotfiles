{ inputs, ... }:

# nixos.gaming: Steam (mkDefault; its LAN ports open only on non-laptops),
# nix-ld, wine, CurseForge (`gaming.curseforge`, default on, off on nomad),
# ntsync for GE-Proton, `linuxPackages_latest` (mkDefault; xps builds its
# NVIDIA driver on it) and the GeForce NOW flatpak (geforcenow.nix, with its
# HM launcher through sharedModules, like the GTNH Prism entry).
# battlenet.nix adds Battle.net through unstable umu-launcher (an early overlay
# that host overlays wrap via `prev`) with unstable GE-Proton, since stable's
# segfaults after login; `gaming.battlenet` (default on, off on nomad) gates it.
# runescape.nix adds Bolt (`gaming.boltLauncher`, default on).
{
  flake.installer.features.gaming = {
    label = "Gaming: Steam, latest kernel, GeForce NOW, Prism, CurseForge";
    order = 10;
  };

  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      isLaptop = config.systemConstants.system.type == "laptop";
    in
    {
      # RuneScape (Bolt, RuneLite) is in runescape.nix, Battle.net in
      # battlenet.nix, the GTNH launcher entry in gtnh.nix.
      imports = [ inputs.self.modules.nixos.geforcenow ];

      options.gaming.curseforge = lib.mkEnableOption "the CurseForge app" // {
        default = true;
      };

      config = {
        # Java is the Minecraft (GTNH) and RuneLite clients: losing a game
        # mid-session costs more than the memory it frees
        memory.earlyoomAvoid = [ "java" ];

        programs.nix-ld.libraries = with pkgs; [
          libGL
          mesa
          libx11
          libxrandr
          libxcursor
          libxi
          libxext
          libxtst
          libxxf86vm
          libpulseaudio
          udev
          stdenv.cc.cc
          openssl
        ];

        # mkDefault: a host whose drivers lag behind (xps, nvidia) picks its own
        boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

        # GE-Proton sets WINENTSYNC=1 but falls back to fsync (wineserver
        # burning CPU) when /dev/ntsync is missing. The module isn't autoloaded,
        # and the node is root-only without a rule; uaccess gives it to the
        # seat user.
        boot.kernelModules = [ "ntsync" ];
        services.udev.extraRules = ''
          KERNEL=="ntsync", TAG+="uaccess"
        '';

        boot.kernel.sysctl."vm.max_map_count" = 2147483642;

        # Java apps (RuneLite via Bolt, Prism) don't follow window resizes under
        # sway (non-reparenting WM) without this; the game stays at its first size
        environment.sessionVariables._JAVA_AWT_WM_NONREPARENTING = "1";

        programs.nix-ld.enable = true;

        programs.gamemode.enable = true;

        programs.steam = {
          # mkDefault: a host can keep the rest of gaming without Steam (nomad)
          enable = lib.mkDefault true;
          # Not on roaming laptops: these open ports on every network joined
          remotePlay.openFirewall = !isLaptop;
          localNetworkGameTransfers.openFirewall = !isLaptop;
          gamescopeSession.enable = true;
          extraCompatPackages = with pkgs; [ proton-ge-bin ];
        };

        # Stable path for Prism instances: a /nix/store JavaPath breaks after GC
        environment.etc."jdk21".source = pkgs.jdk21;

        environment.systemPackages =
          with pkgs;
          [
            discord
            mangohud
            prismlauncher
            wineWow64Packages.stable
            winetricks
          ]
          ++ lib.optional config.gaming.curseforge local.curseforge;

        # The GTNH Prism instance's launcher entry, alongside prismlauncher above,
        # and the GeForce NOW launcher for the Flatpak installed above
        home-manager.sharedModules = with inputs.self.modules.homeManager; [
          gtnhLauncher
          geforcenow
        ];
      };
    };
}
