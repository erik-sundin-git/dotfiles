{ inputs, ... }:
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
      pkgsUnstable,
      ...
    }:
    let
      isLaptop = config.systemConstants.system.type == "laptop";
    in
    {
      imports = [ inputs.self.modules.nixos.geforcenow ];

      # Off on nomad: 1.5G (plus a JDK 17) for RuneScape
      options.gaming.boltLauncher = lib.mkEnableOption "Bolt, the RuneScape launcher" // {
        default = true;
      };

      # Off on nomad: Battle.net through umu-launcher, unused there
      options.gaming.battlenet = lib.mkEnableOption "Battle.net via umu-launcher" // {
        default = true;
      };

      config = {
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

        # Stable umu-launcher (1.4.0) can fail the SteamRT4 bootstrap's digest
        # validation, which breaks Battle.net. mkBefore: host overlays (xps's
        # nvidia-offload wrapper) then wrap this one via prev.
        nixpkgs.overlays = lib.mkIf config.gaming.battlenet (
          lib.mkBefore [
            (_final: _prev: { umu-launcher = pkgsUnstable.umu-launcher; })
          ]
        );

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
            local.curseforge
            mangohud
            prismlauncher
            wineWow64Packages.stable
            winetricks
          ]
          ++ lib.optional config.gaming.boltLauncher bolt-launcher;

        # The GTNH Prism instance's launcher entry, alongside prismlauncher above,
        # and the GeForce NOW launcher for the Flatpak installed above
        home-manager.sharedModules =
          with inputs.self.modules.homeManager;
          [
            gtnhLauncher
            geforcenow
          ]
          ++ lib.optionals config.gaming.boltLauncher [
            # A RuneLite notification (idle, low HP, ...) focuses the game's
            # window, which switches to its workspace. Sway only; dunst runs
            # the script for each notification whose appname matches.
            (
              { config, ... }:
              let
                sway = config.wayland.windowManager.sway;
              in
              {
                services.dunst.settings.runelite = lib.mkIf sway.enable {
                  appname = "RuneLite";
                  script = toString (
                    pkgs.writeShellScript "runelite-focus" ''
                      exec ${sway.package}/bin/swaymsg -q '[class="net-runelite-client-RuneLite"] focus'
                    ''
                  );
                };
              }
            )
            # An "Old School RuneScape" launcher entry (fuzzel, mod+d). Bolt has
            # no CLI to start a game, so it opens Bolt; OSRS is started from there.
            # genericName "OSRS" so typing osrs matches (fuzzel searches it).
            {
              xdg.desktopEntries.osrs = {
                name = "Old School RuneScape";
                genericName = "OSRS";
                exec = "bolt-launcher";
                # The official OSRS site's favicon (its largest size)
                icon = "${pkgs.fetchurl {
                  url = "https://www.runescape.com/img/rsp777/os-favicon-196x196.png";
                  hash = "sha256-DktiNv0dAg7dtUI4h4+j2iO+Ufxuut0a+SyFb1kltsI=";
                }}";
                categories = [ "Game" ];
                settings.Keywords = "osrs;runescape;runelite;bolt;";
              };
            }
          ]
          ++ lib.optionals config.gaming.battlenet [
            inputs.battlenet-umu.homeModules.default
            ({ ... }: {
              programs.battlenet-umu = {
                enable = true;
                # Stable's GE-Proton11-1: the client (2.53) segfaults in
                # battle.net.dll right after the login page loads
                games = [
                  {
                    name = "Battle.net";
                    proton = pkgsUnstable.proton-ge-bin;
                  }
                ];
              };
            })
          ];
      };
    };
}
