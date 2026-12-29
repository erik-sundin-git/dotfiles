{ lib, python3Packages }:
python3Packages.buildPythonApplication {
  pname = "org-mcp";
  version = "0.1.0";
  pyproject = true;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./pyproject.toml
      (lib.fileset.fileFilter (file: file.hasExt "py") ./org_mcp)
      (lib.fileset.fileFilter (file: file.hasExt "py") ./tests)
    ];
  };

  build-system = [ python3Packages.setuptools ];
  dependencies = with python3Packages; [
    mcp_1
    jsonschema
  ];

  nativeCheckInputs = [ python3Packages.pytestCheckHook ];
  preCheck = ''
    export TEST_ORG_MCP="$out/bin/org-mcp"
  '';
  pythonImportsCheck = [ "org_mcp.server" ];
  meta = {
    description = "Manage local Org tasks over MCP stdio";
    mainProgram = "org-mcp";
    platforms = lib.platforms.linux;
  };
}
