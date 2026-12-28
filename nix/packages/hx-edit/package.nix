{
  lib,
  stdenv,
  pkgsCross,
  fetchFromGitHub,
  libusb1,
  wineWow64Packages,
  coreutils,
  libnotify,
  util-linux,
  writeShellApplication,
  makeDesktopItem,
  symlinkJoin,
  writeTextDir,
}:

# Line 6 HX Edit (Windows) under Wine for the HX Stomp. Wine has no USB hub
# tree or WinUSB, so HX Edit never finds the pedal by itself; the bridge is a
# pthreadVC2.dll that takes over HX Edit's USB calls and sends them to hxusbd,
# a native daemon that uses only the pedal's editor interface (USB audio and
# MIDI stay with the kernel).
#
# Upstream supports only the HX Stomp XL (0e41:4253). The Stomp's (0e41:4246)
# descriptors differ from it in nothing but the product id, hence the sed.
#
# HX Edit isn't redistributable: hx-edit.sh installs it from a downloaded
# installer into its own prefix.
let
  src = fetchFromGitHub {
    owner = "pablomperezm";
    repo = "hx-edit-linux-bridge";
    rev = "4e6340c80e0821201cf19d20ba92691c80491785";
    hash = "sha256-tpIfAhd8Gc3RbGaGTmE2ATu0EBH7ml1SWV7pf4e1qns=";
  };

  toStomp = ''
    substituteInPlace src/bridge.c --replace-fail 4253 4246 --replace-fail "HX Stomp XL" "HX Stomp"
    substituteInPlace src/hxusbd.c --replace-fail 0x4253 0x4246
  '';

  dll = pkgsCross.mingw-msvcrt-i686.stdenv.mkDerivation {
    pname = "hx-edit-bridge-dll";
    version = "0.1.0";
    inherit src;
    postPatch = toStomp;
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      $CC -O1 -shared -static-libgcc -o pthreadVC2.dll src/bridge.c src/pthreadVC2.def -lws2_32 -ladvapi32
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm644 pthreadVC2.dll $out/lib/pthreadVC2.dll
      runHook postInstall
    '';
  };

  hxusbd = stdenv.mkDerivation {
    pname = "hxusbd";
    version = "0.1.0";
    inherit src;
    postPatch = toStomp;
    buildInputs = [ libusb1 ];
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      $CC -O2 -o hxusbd src/hxusbd.c -lusb-1.0 -lpthread
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 hxusbd $out/bin/hxusbd
      runHook postInstall
    '';
  };

  launcher = writeShellApplication {
    name = "hx-edit";
    runtimeInputs = [
      coreutils
      hxusbd
      libnotify
      util-linux
      wineWow64Packages.stable
    ];
    runtimeEnv.BRIDGE_DLL = "${dll}/lib/pthreadVC2.dll";
    text = builtins.readFile ./hx-edit.sh;
  };

  desktopItem = makeDesktopItem {
    name = "hx-edit";
    desktopName = "HX Edit";
    comment = "Line 6 HX Stomp editor";
    exec = "hx-edit";
    icon = "audio-card";
    categories = [
      "AudioVideo"
      "Audio"
    ];
    startupWMClass = "hx edit.exe";
  };

  # 70-: uaccess is applied by 73-seat-late.rules, so it would come too late in
  # services.udev.extraRules (99-local.rules)
  udevRule = writeTextDir "lib/udev/rules.d/70-line6-hx.rules" ''
    SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="0e41", TAG+="uaccess"
  '';
in
symlinkJoin {
  name = "hx-edit";
  paths = [
    launcher
    desktopItem
    udevRule
  ];
  passthru = { inherit dll hxusbd; };
  meta = {
    description = "Line 6 HX Edit under Wine with a USB bridge for the HX Stomp";
    homepage = "https://github.com/pablomperezm/hx-edit-linux-bridge";
    license = lib.licenses.mit;
    mainProgram = "hx-edit";
    platforms = [ "x86_64-linux" ];
  };
}
