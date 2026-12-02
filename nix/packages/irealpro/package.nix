{ lib, callPackage }:

callPackage ../../lib/electron-deb.nix { } {
  pname = "irealpro";
  source = lib.importJSON ./source.json;
  debDir = "iRealPro";
  binary = "irealpro";
  extraShare = [ "metainfo" ];

  meta = {
    description = "iReal Pro - music practice tool with chord charts and backing tracks";
    homepage = "https://www.irealpro.com";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "irealpro";
  };
}
