{ inputs, ... }:
{
  flake.modules.homeManager.desktopApps =
    {
      config,
      lib,
      pkgs,
      pkgsUnstable,
      ...
    }:
    {
      # Off on nomad
      options.desktopApps.lento = lib.mkEnableOption "lento, the music slow-downer" // {
        default = true;
      };

      config.home.packages =
        with pkgs;
        [
          qbittorrent
          ffmpeg
          yt-dlp
          ledger
          hledger # with ~/notes/Ekonomi/hledger
          fastfetch
          spotify
          # Proton Drive CLI (not in nixos-26.05 yet)
          pkgsUnstable.proton-drive-cli
          # Bokio bookkeeping API, see the bokio skill
          local.bokio
        ]
        # Music slow-downer (the lento flake input, fetched from GitHub)
        ++
          lib.optional config.desktopApps.lento
            inputs.lento.packages.${pkgs.stdenv.hostPlatform.system}.lento;

      # Proton Drive shorthands; remote paths look like /my-files/<path>
      config.programs.bash.shellAliases = {
        pd = "proton-drive";
        pdls = "proton-drive filesystem list"; # pdls /my-files
        pdget = "proton-drive filesystem download"; # pdget /my-files/a.zip ~/
        pdput = "proton-drive filesystem upload"; # pdput ./a.zip /my-files
      };
    };
}
