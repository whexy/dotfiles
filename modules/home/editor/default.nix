# Editor group: Neovim, Neovide, VS Code, and per-language editing support. Each
# `editor.<language>.enable` installs the language toolchain together with
# its language servers and formatters.
{
  config,
  inputs,
  lib,
  ...
}@args:
let
  cfg = config.dotfiles.editor;
in
{
  options.dotfiles.editor = {
    neovim = {
      enable = lib.mkEnableOption "Neovim";
      dev = lib.mkEnableOption "the full-featured development Neovim setup";
    };
    neovide.enable = lib.mkEnableOption "Neovide (Neovim GUI)";
    vscode = {
      enable = lib.mkEnableOption "VS Code with Neovim as its editor";
      neovim.enable = lib.mkOption {
        type = lib.types.bool;
        default =
          cfg.vscode.enable
          || cfg.neovim.enable && (cfg.neovim.dev || (args.osConfig.dotfiles.host.wsl or false));
        defaultText = lib.literalExpression ''
          vscode.enable || neovim.enable && (neovim.dev || osConfig.dotfiles.host.wsl)
        '';
        description = ''
          Whether to put `nvim-vscode` on the profile: the Neovim that
          vscode-neovim starts in VS Code windows on this machine, both local
          ones and Remote-SSH ones from another machine. A Remote-SSH host
          without it has no Neovim for VS Code.
        '';
      };
    };

    c.enable = lib.mkEnableOption "C/C++ editing support";
    config.enable = lib.mkEnableOption "config file (YAML/TOML/JSON) editing support";
    go.enable = lib.mkEnableOption "Go editing support";
    haskell.enable = lib.mkEnableOption "Haskell editing support";
    javascript.enable = lib.mkEnableOption "JavaScript/TypeScript editing support";
    lua.enable = lib.mkEnableOption "Lua editing support";
    markdown.enable = lib.mkEnableOption "Markdown editing support";
    nix.enable = lib.mkEnableOption "Nix editing support";
    python.enable = lib.mkEnableOption "Python editing support";
    rust.enable = lib.mkEnableOption "Rust editing support";
    shell.enable = lib.mkEnableOption "shell script editing support";
    typst.enable = lib.mkEnableOption "Typst editing support";
    zig.enable = lib.mkEnableOption "Zig editing support";
  };

  imports = [
    inputs.nixvim.homeModules.nixvim
    ./neovim.nix
    ./neovim-dev.nix
    ./neovide.nix
    ./vscode.nix
    ./c.nix
    ./config.nix
    ./go.nix
    ./haskell.nix
    ./javascript.nix
    ./lua.nix
    ./markdown.nix
    ./nix.nix
    ./python.nix
    ./rust.nix
    ./shell.nix
    ./typst.nix
    ./zig.nix
  ];
}
