{
  lib,
  callPackage,
  icu,
  openssl,
  zlib,
  krb5,
}:

callPackage ../../lib/electron-deb.nix { } {
  pname = "curseforge";
  source = lib.importJSON ./source.json;
  debDir = "CurseForge";
  binary = "curseforge";

  # Curse.Agent.Host, the bundled .NET agent
  extraBuildInputs = [
    icu
    openssl
    zlib
    krb5
  ];
  # .NET dlopens these instead of linking them
  extraRuntimeLibs = [
    icu
    openssl
    krb5
  ];

  meta = {
    description = "CurseForge - mod manager for Minecraft, WoW and other games";
    homepage = "https://curseforge.overwolf.com";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "curseforge";
  };
}
