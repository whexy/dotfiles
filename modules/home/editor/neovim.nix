# Minimal Nixvim configuration shared by base and development profiles.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.editor;
  style = import ../terminal/style.nix;
  modernBorland = pkgs.vimUtils.buildVimPlugin {
    pname = "vim-colors-modern-borland";
    version = "2024-03-03";
    src = pkgs.fetchFromGitHub {
      owner = "letorbi";
      repo = "vim-colors-modern-borland";
      rev = "9da28b3049481ac098f555834db1607a265eb7bc";
      hash = "sha256-ybSdRHuNOTLGo39B5Q4oJLjqYlwa3pm85eVfrFcrOL8=";
    };
  };
in
{
  config = lib.mkIf cfg.neovim.enable {
    programs.nixvim = lib.mkMerge [
      (import ./neovim-core.nix { })
      {
        enable = true;
        package = pkgs.neovim-unwrapped;
        nixpkgs.pkgs = pkgs;
        # The nixvim option man page comes from a second, complete nixvim
        # evaluation against nixvim's own nixpkgs, which every host evaluation
        # would otherwise pay for.
        enableMan = false;
        luaLoader.enable = true;
        wrapRc = true;
        impureRtp = true;
        extraPlugins = [ modernBorland ];
        defaultEditor = false;
        viAlias = true;
        vimAlias = true;

        opts = {
          background = "dark";
          number = true;
          relativenumber = true;
          confirm = true;
          undofile = true;
          undolevels = 1000000;
          mouse = "a";
          expandtab = true;
          shiftwidth = 2;
          tabstop = 2;
          shiftround = true;
          autoindent = true;
          smartindent = true;
          formatoptions = "jcroqlnt";
          inccommand = "nosplit";
          grepprg = "rg --vimgrep";
          grepformat = "%f:%l:%c:%m";
          cursorline = true;
          signcolumn = "yes";
          ruler = true;
          laststatus = if cfg.neovim.dev then 3 else 2;
          termguicolors = true;
          showmode = false;
          scrolloff = 4;
          sidescrolloff = 8;
          splitbelow = true;
          splitright = true;
          splitkeep = "screen";
          wrap = false;
          linebreak = true;
          foldmethod = "indent";
          foldlevel = 99;
          virtualedit = "block";
          wildmode = "longest:full,full";
        };

        keymaps = [
          {
            mode = [
              "n"
              "x"
            ];
            key = "j";
            action = "v:count == 0 ? 'gj' : 'j'";
            options = {
              expr = true;
              silent = true;
              desc = "Down";
            };
          }
          {
            mode = [
              "n"
              "x"
            ];
            key = "k";
            action = "v:count == 0 ? 'gk' : 'k'";
            options = {
              expr = true;
              silent = true;
              desc = "Up";
            };
          }
          {
            mode = [
              "i"
              "n"
              "s"
            ];
            key = "<esc>";
            # <C-l> moves between windows, so normal-mode <Esc> also clears
            # the multicursors Neovim's default <C-l> would. Insert mode keeps
            # them: leaving insert must not end a multicursor edit.
            action.__raw = ''
              function()
                vim.cmd("noh")
                if vim.fn.mode() == "n" then
                  vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)
                end
                return "<esc>"
              end
            '';
            options = {
              expr = true;
              desc = "Escape and Clear Highlights and Cursors";
            };
          }
          {
            mode = [
              "i"
              "x"
              "n"
              "s"
            ];
            key = "<C-s>";
            action = "<cmd>w<cr><esc>";
            options.desc = "Save File";
          }
        ];

        extraConfigLuaPre = ''
          if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
            vim.g.clipboard = "osc52"
          end
        '';

        extraConfigLuaPost = ''
          local nostalgia_mode_file = ${lib.generators.toLua { } (style.nostalgia.file config.xdg.stateHome)}

          local function apply_dotfiles_mode()
            if vim.fn.filereadable(nostalgia_mode_file) == 1 then
              vim.g.BorlandStyle = "classic"
              vim.cmd.colorscheme("modern-borland")
            else
              vim.g.BorlandStyle = nil
              vim.cmd.colorscheme(${
                lib.generators.toLua { } (if cfg.neovim.dev then "gruvbox" else "default")
              })
            end
          end

          apply_dotfiles_mode()
          vim.api.nvim_create_autocmd("Signal", {
            pattern = "SIG${style.nostalgia.signal}",
            callback = apply_dotfiles_mode,
            desc = "Reload the dotfiles visual mode",
          })
        '';
      }
    ];

    home.sessionVariables =
      let
        nvim = lib.getExe config.programs.nixvim.build.package;
      in
      {
        EDITOR = nvim;
        VISUAL = nvim;
        SUDO_EDITOR = nvim;
      };

    home.shellAliases = {
      e = "nvim";
      r = "nvim -RM";
    };
  };
}
