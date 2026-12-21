{ inputs, ... }:
{
  flake.modules.homeManager.desktopApps =
    { pkgs, pkgsUnstable, ... }:
    {
      home.packages = with pkgs; [
        qbittorrent
        ffmpeg
        yt-dlp
        ledger
        fastfetch
        spotify
        # Proton Drive CLI (not in nixos-26.05 yet)
        pkgsUnstable.proton-drive-cli
        # Music slow-downer (the lento flake input, fetched from GitHub)
        inputs.lento.packages.${pkgs.stdenv.hostPlatform.system}.lento
      ];

      # Proton Drive shorthands; remote paths look like /my-files/<path>
      programs.bash.shellAliases = {
        pd = "proton-drive";
        pdls = "proton-drive filesystem list"; # pdls /my-files
        pdget = "proton-drive filesystem download"; # pdget /my-files/a.zip ~/
        pdput = "proton-drive filesystem upload"; # pdput ./a.zip /my-files
      };
    };
}
