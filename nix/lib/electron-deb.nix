# Builder for Electron apps shipped as a .deb (iRealPro, CurseForge). Called
# with callPackage; returns a function taking the per-app specifics. Lives
# outside nix/modules and nix/packages so neither auto-importer picks it up.
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libappindicator-gtk3,
  libdrm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libuuid,
  libxkbcommon,
  mesa,
  nspr,
  nss,
  pango,
  systemd,
  xdg-utils,
  libx11,
  libxscrnsaver,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxrandr,
  libxrender,
  libxtst,
  libxcb,
  libxkbfile,
  libxshmfence,
}:

{
  pname,
  # parsed source.json: { version; url; hash; ... }
  source,
  # directory under /opt in the .deb, and the binary name inside it
  debDir,
  binary,
  meta,
  # extra `cp -r usr/share/<x> $out/share/` lines (e.g. metainfo)
  extraShare ? [ ],
  extraBuildInputs ? [ ],
  # libraries the app dlopens, added to LD_LIBRARY_PATH next to libglvnd
  extraRuntimeLibs ? [ ],
}:

stdenv.mkDerivation {
  inherit pname;
  inherit (source) version;

  src = fetchurl { inherit (source) url hash; };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups.lib
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libappindicator-gtk3
    libdrm
    libglvnd
    libnotify
    libpulseaudio
    libsecret
    libuuid
    libxkbcommon
    mesa
    nspr
    nss
    pango
    stdenv.cc.cc.lib
    systemd
    libx11
    libxscrnsaver
    libxcomposite
    libxcursor
    libxdamage
    libxext
    libxfixes
    libxi
    libxrandr
    libxrender
    libxtst
    libxcb
    libxkbfile
    libxshmfence
  ]
  ++ extraBuildInputs;

  dontWrapGApps = true;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/opt $out/bin $out/share
    cp -r opt/${debDir} $out/opt/${binary}
    cp -r usr/share/applications $out/share/
    cp -r usr/share/icons $out/share/
    ${lib.concatMapStrings (d: "cp -r usr/share/${d} $out/share/\n") extraShare}
    substituteInPlace $out/share/applications/${binary}.desktop \
      --replace-fail /opt/${debDir}/${binary} $out/bin/${binary}

    runHook postInstall
  '';

  # gappsWrapperArgs is filled by a preFixupPhases hook, so it is still
  # empty during installPhase
  preFixup = ''
    # No setuid helper in the store; Electron falls back to the
    # user-namespace sandbox when chrome-sandbox is absent
    rm -f $out/opt/${binary}/chrome-sandbox

    makeWrapper $out/opt/${binary}/${binary} $out/bin/${binary} \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath ([ libglvnd ] ++ extraRuntimeLibs)} \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto}}"
  '';

  inherit meta;
}
