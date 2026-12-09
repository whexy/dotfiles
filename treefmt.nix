# treefmt.nix
#
# Single source of truth for formatting. Consumed by:
#   - `nix fmt`                         (flake.formatter)
#   - the `treefmt` git pre-commit hook (devShell + checks.<system>.pre-commit)
#
# Formatter choices mirror the Neovim config's languages
# (modules/home/editor/nvim/lua/dotfiles/languages.lua) so editor and CLI agree.
_: {
  projectRootFile = "flake.nix";
  programs = {
    nixfmt.enable = true; # .nix          (nixfmt-rfc-style)
    prettier.enable = true; # css, html, json, md, yaml
    ruff-check.enable = true; # .py lint, with safe fixes (ruff.toml)
    ruff-format.enable = true; # .py
    stylua.enable = true; # .lua
    # shell scripts, two-space indent and simplified: treefmt-nix's
    # defaults are tabs without -s.
    shfmt = {
      enable = true;
      indent_size = 2;
      simplify = true;
    };
    taplo.enable = true; # .toml
  };
  settings.global.excludes = [
    "*.age"
    "*.jpg"
    "flake.lock"
    "result/*"
  ];
}
