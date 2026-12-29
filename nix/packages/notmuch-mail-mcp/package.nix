{
  lib,
  fetchFromGitHub,
  python3Packages,
  notmuch,
}:
let
  # Standalone flake packages use stable (MCP 1.29 on 26.11). Drop this
  # backport when stable catches up with the 1.30 SDK in our unstable pin.
  sdk = python3Packages.mcp_1;
  mcp =
    if lib.versionAtLeast sdk.version "1.30" then
      sdk
    else
      sdk.overridePythonAttrs {
        version = "1.30.0";
        src = fetchFromGitHub {
          owner = "modelcontextprotocol";
          repo = "python-sdk";
          tag = "v1.30.0";
          hash = "sha256-EkmTqsK+vBJcURuwFkhtNJMFgtzgw/7Cd+Fpav4P/ko=";
        };
      };
in
python3Packages.buildPythonApplication {
  pname = "mail-mcp";
  version = "0.2.0";
  pyproject = true;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./pyproject.toml
      (lib.fileset.fileFilter (file: file.hasExt "py") ./mail_mcp)
      (lib.fileset.fileFilter (file: file.hasExt "py") ./tests)
    ];
  };

  build-system = [ python3Packages.setuptools ];
  dependencies = [ mcp ];
  makeWrapperArgs = [
    "--prefix"
    "PATH"
    ":"
    (lib.makeBinPath [ notmuch ])
  ];

  nativeCheckInputs = [
    python3Packages.pytestCheckHook
    notmuch
  ];
  pythonImportsCheck = [ "mail_mcp.server" ];
  meta = {
    description = "Read selected notmuch messages over MCP stdio";
    mainProgram = "mail-mcp";
    platforms = lib.platforms.linux;
  };
}
