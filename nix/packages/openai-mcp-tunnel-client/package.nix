{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "openai-mcp-tunnel-client";
  version = "0.0.23";

  src = fetchurl {
    url = "https://github.com/openai/tunnel-client/releases/download/v${finalAttrs.version}/tunnel-client-v${finalAttrs.version}-linux-amd64.zip";
    hash = "sha256-7+yUFcSlZfVp2Ty1NXgkKL9T0OyVZq+7gKNS6FJcGS8=";
  };

  # Only the outbound stdio client is needed. Leave cloudflared in the archive.
  nativeBuildInputs = [ unzip ];
  dontUnpack = true;
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    unzip -q "$src" tunnel-client LICENSE NOTICE
    install -Dm755 tunnel-client "$out/bin/tunnel-client"
    install -Dm644 -t "$out/share/doc/openai-mcp-tunnel-client" LICENSE NOTICE
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    "$out/bin/tunnel-client" --version | grep -F "${finalAttrs.version}"
  '';

  meta = {
    description = "OpenAI Secure MCP Tunnel client";
    homepage = "https://github.com/openai/tunnel-client";
    license = lib.licenses.asl20;
    mainProgram = "tunnel-client";
    platforms = [ "x86_64-linux" ];
  };
})
