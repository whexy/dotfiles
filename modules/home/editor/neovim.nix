# Neovim, configured by ./nvim: an ordinary config directory that runs the
# same without Nix (see its README.md). Nix installs Neovim and the tools the
# config finds on PATH, and links the directory; it generates none of the
# editor's behavior.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.editor;

  # Without the development setup, the config's minimal profile: no plugins.
  neovim = pkgs.symlinkJoin {
    pname = "neovim";
    inherit (pkgs.neovim-unwrapped) version;
    paths = [ pkgs.neovim-unwrapped ];
    nativeBuildInputs = lib.optional (!cfg.neovim.dev) pkgs.makeWrapper;
    postBuild = ''
      ln -s nvim $out/bin/vi
      ln -s nvim $out/bin/vim
    ''
    + lib.optionalString (!cfg.neovim.dev) ''
      wrapProgram $out/bin/nvim --set-default NVIM_PROFILE minimal
    '';
    meta.mainProgram = "nvim";
  };
in
{
  config = lib.mkIf cfg.neovim.enable {
    home = {
      packages = [
        neovim
      ]
      # The system clipboard on Wayland.
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.wl-clipboard
      # The config builds its Tree-sitter parsers; the C module brings clang.
      ++ lib.optionals cfg.neovim.dev (
        [ pkgs.tree-sitter ] ++ lib.optional (!cfg.c.enable) pkgs.stdenv.cc
      );

      sessionVariables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
        SUDO_EDITOR = "${config.home.profileDirectory}/bin/nvim";
      };

      shellAliases = {
        e = "nvim";
        r = "nvim -RM";
      };
    };

    # Each file is its own link, so the directories are ordinary ones: a copy
    # of the config (`:connect ssh://` copies it to the remote) can then be
    # replaced, which read-only directories from the store would prevent.
    xdg.configFile.nvim = {
      source = ./nvim;
      recursive = true;
    };
  };
}
