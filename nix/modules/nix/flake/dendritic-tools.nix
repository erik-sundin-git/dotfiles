{
  inputs,
  ...
}:
{
  # setup of tools for dendritic pattern

  # Simplify Nix Flakes with the module system
  # https://github.com/hercules-ci/flake-parts

  # Import all nix files in a directory tree.
  # https://github.com/vic/import-tree

  imports = [
    inputs.flake-parts.flakeModules.modules
    # Not den's flakeModules.dendritic: that one also sets flake-file options,
    # and flake-file isn't used here (flake.nix is maintained by hand)
    inputs.den.flakeModule
  ];

  # No aarch64 host; listing it evaluated every perSystem output twice
  systems = [ "x86_64-linux" ];

  # perSystem's `pkgs` (packages, checks, dev shell, formatter), with unfree
  # allowed like the hosts
  perSystem =
    { system, ... }:
    {
      _module.args.pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
    };
}
