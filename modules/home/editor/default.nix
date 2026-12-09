# Editor group: Neovim, Neovide, VS Code, and per-language editing support
# (languages.nix, which declares `editor.<language>.enable`).
{ lib, ... }:
{
  options.dotfiles.editor = {
    neovim = {
      enable = lib.mkEnableOption "Neovim";
      dev = lib.mkEnableOption ''
        the full Neovim configuration (plugins, LSP, completion, formatting)
        and its tools; without it, Neovim runs the config's minimal profile
      '';
    };
    neovide.enable = lib.mkEnableOption "Neovide (Neovim GUI)";
    vscode.enable = lib.mkEnableOption "VS Code with Neovim as its editor";
  };

  imports = [
    ./neovim.nix
    ./neovide.nix
    ./vscode.nix
    ./languages.nix
  ];
}
