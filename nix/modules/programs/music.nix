{ inputs, ... }:

# nixos.music: the music practice tools. Only lists imports.
{
  flake.modules.nixos.music = {
    imports = with inputs.self.modules.nixos; [
      hxEdit
      lento
    ];
  };
}
