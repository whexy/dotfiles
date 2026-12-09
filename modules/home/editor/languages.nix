# Per-language editing support. `editor.<language>.enable` installs the
# language's `packages` (its toolchain) and, with the development Neovim, its
# `tools`: the language servers, formatters and linters that the Neovim
# config's matching entry (nvim/lua/dotfiles/languages.lua) finds on PATH.
{
  config,
  lib,
  pkgs,
  perSystem,
  ...
}:
let
  cfg = config.dotfiles.editor;

  languages = with pkgs; {
    c = {
      description = "C/C++";
      packages = [
        clang
        cmake
        gdb
        gnumake
        llvm
        man-pages # Linux API man pages (sections 2-7)
        man-pages-posix # POSIX man pages (listen, socket, etc.)
      ]
      # GDB does not run on Apple silicon.
      ++ lib.optional stdenv.hostPlatform.isLinux perSystem.pwndbg.pwndbg;
      tools = [ clang-tools ];
    };
    config = {
      description = "config file (YAML/TOML/JSON)";
      tools = [
        prettier
        tombi
        vscode-langservers-extracted
        yaml-language-server
        yamlfmt
      ];
    };
    go = {
      description = "Go";
      packages = [ go ];
      tools = [
        golangci-lint
        gopls
      ];
    };
    haskell = {
      description = "Haskell";
      packages = [
        cabal-install
        ghc
      ];
      tools = [ haskell-language-server ];
    };
    javascript = {
      description = "JavaScript/TypeScript";
      packages = [
        bun
        deno
        nodejs
      ];
      tools = [
        prettier
        vscode-langservers-extracted # ESLint's server
        vtsls
      ];
    };
    lua = {
      description = "Lua";
      tools = [
        lua-language-server
        stylua
      ];
    };
    markdown = {
      description = "Markdown and MDX";
      tools = [
        mdx-language-server
        prettier
      ];
    };
    nix = {
      description = "Nix";
      tools = [
        nixd
        nixfmt
      ];
    };
    python = {
      description = "Python";
      packages = [
        python3 # whatever version the channel provides
        uv
      ];
      tools = [
        basedpyright
        ruff
      ];
    };
    rust = {
      description = "Rust";
      # rustup also provides rust-analyzer and rustfmt.
      packages = [ rustup ];
    };
    shell = {
      description = "shell script";
      tools = [
        shellcheck
        shfmt
      ];
    };
    typst = {
      description = "Typst";
      packages = [ typst ];
      # websocat is the WebSocket client of Neovim's live preview.
      tools = [
        tinymist
        typstyle
        websocat
      ];
    };
    zig = {
      description = "Zig";
      packages = [ zig ];
      tools = [ zls ];
    };
  };
in
{
  options.dotfiles.editor = lib.mapAttrs (_: language: {
    enable = lib.mkEnableOption "${language.description} editing support";
  }) languages;

  config.home.packages = lib.concatLists (
    lib.mapAttrsToList (
      name: language:
      lib.optionals cfg.${name}.enable (
        language.packages or [ ]
        ++ lib.optionals (cfg.neovim.enable && cfg.neovim.dev) (language.tools or [ ])
      )
    ) languages
  );
}
