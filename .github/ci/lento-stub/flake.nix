# Stand-in for the lento input (a private repo, locked to a local checkout),
# so CI can evaluate nomad: eval.yml and build.yml pass
# --override-input lento ./.github/ci/lento-stub. nixpkgs follows ours.
{
  outputs =
    { nixpkgs, ... }:
    {
      packages.x86_64-linux.lento = nixpkgs.legacyPackages.x86_64-linux.writeShellScriptBin "lento" "";
    };
}
