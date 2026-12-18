{ ... }:
{
  flake.modules.homeManager.desktopApps =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        qbittorrent
        ffmpeg
        yt-dlp
        ledger
        fastfetch
        spotify
      ];
    };
}
