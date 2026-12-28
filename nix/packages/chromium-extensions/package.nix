{
  lib,
  fetchurl,
  fetchzip,
  jq,
  linkFarm,
  runCommand,
}:

# Pinned browser extensions for homeManager.chromium: ungoogled-chromium ignores
# extensions declared by update URL, but installs a local .crx. The pins are in
# extensions.json, refreshed by `nix run .#update-extensions`. To add one, add
# its Web Store `name` and `id` there with empty version/url/hash and run that
# (`latest` is only for a .crx outside the Web Store).
let
  pins = lib.importJSON ./extensions.json;

  # The shape programs.chromium.extensions takes
  extensions = map (e: {
    inherit (e) id version;
    crxPath = fetchurl {
      name = "${e.id}-${e.version}.crx";
      inherit (e) url hash;
    };
  }) pins.crx;

  # Manifest V2, so no longer in the Web Store: loaded unpacked from the GitHub
  # release. The manifest key (a throwaway public key) fixes the extension ID,
  # which would otherwise follow the store path and lose the settings on every
  # update.
  ublockKey = "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAzHOWO4TjdyVokXP1rFkwHSv2+Oope0b3dhZgnpWM2UngZjF/Eyo8uGt9xxiSz47WZv8JK7W1YvHk2ceSewI2SdYboUT/YHL+MCAg3xanhsDCcssekNIiH0PxZlVbtmwgf+k89xadvWLpq4aK0gM/eUko50VD4ETT7S7LhgbKuzULUgiF2scf2isEoWJz6GFQZxthawsPPGgMe1KkLgs3+4j2kZ5fBTumIKbDvo2XpGrBVx1mVLsENJzrOJk+/P6Hh0JXxq1UunVntnklA65Z7vytLop4hKZHOyqdNSDH+OBqRULz+LQ8PsPQDrfPBHeOUtF9i5iMUuC7/F3Ospr5qQIDAQAB";
  ublockSrc = fetchzip {
    inherit (pins.ublockOrigin) hash;
    url =
      let
        v = pins.ublockOrigin.version;
      in
      "https://github.com/gorhill/uBlock/releases/download/${v}/uBlock0_${v}.chromium.zip";
  };
  ublockOrigin = runCommand "ublock-origin-chromium-${pins.ublockOrigin.version}" { } ''
    cp -r --no-preserve=mode ${ublockSrc} $out
    ${lib.getExe jq} --arg key "${ublockKey}" '. + { key: $key }' \
      ${ublockSrc}/manifest.json > $out/manifest.json
  '';
in
# Building this fetches every extension, which is how CI checks an update
linkFarm "chromium-extensions" (
  [
    {
      name = "ublock-origin";
      path = ublockOrigin;
    }
  ]
  ++ map (e: {
    name = "${e.id}.crx";
    path = e.crxPath;
  }) extensions
)
// {
  inherit extensions ublockOrigin;
}
