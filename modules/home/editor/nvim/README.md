# Neovim configuration

An ordinary Neovim config directory: `init.lua`, modules under
`lua/dotfiles/`, and `nvim-pack-lock.json`, which pins every plugin. It
needs nothing from Nix, so the same directory runs on NixOS, macOS, any Linux
and remote hosts.

Neovim 0.12 or later. Plugins are installed by Neovim's own manager,
`vim.pack`, which needs `git`.

## Set up

Copy or link this directory to `~/.config/nvim` and start `nvim`. The first
start downloads the plugins at the locked revisions.

In the dotfiles, Home Manager links it there (`modules/home/editor/neovim.nix`)
and installs Neovim and the tools below.

## Profiles

| Profile   | When                   | Loads                                                        |
| --------- | ---------------------- | ------------------------------------------------------------ |
| `full`    | default                | plugins, LSP, completion, formatting, Tree-sitter            |
| `minimal` | `NVIM_PROFILE=minimal` | options, keymaps and colors; downloads nothing               |
| `vscode`  | inside vscode-neovim   | editing plugins only; VS Code's commands for everything else |

## Tools

Language servers, formatters and linters are used when their executable is on
`PATH`; nothing is downloaded for them. `lua/dotfiles/languages.lua` lists
them per language. Tree-sitter parsers are built on first start when the
`tree-sitter` CLI (0.26.1 or later) and a C compiler are on `PATH`.

`:checkhealth dotfiles` shows what this machine has.

## Remote hosts

With Neovim 0.13, `:connect ssh://host` copies this directory to
`~/.config/nvim-remote/` on the host and runs Neovim there, installing it when
the host's is older. The host installs the plugins itself and uses its own
tools, found on the `PATH` of a non-interactive SSH command.

## Update plugins

Run `:lua vim.pack.update()` in Neovim (`:packupdate` in 0.13), confirm
with `:write`, then commit the changed `nvim-pack-lock.json`. The dotfiles' nightly update
does not move these pins.
Where the config is read-only, as under Home Manager, run that update with
the dotfiles checkout as the config, from the checkout:

```sh
cfg=$(mktemp -d) && ln -s "$PWD/modules/home/editor/nvim" "$cfg/nvim" &&
  XDG_CONFIG_HOME=$cfg nvim +'lua vim.pack.update()'
```

An installed plugin whose lockfile revision changed is reinstalled at that
revision on the next start.
