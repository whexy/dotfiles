-- Neovim configuration. See README.md for how plugins are pinned.
--
-- Profiles:
-- full     terminal Neovim with plugins, LSP, completion and formatting
-- minimal  options, keymaps and colors only: no plugin is downloaded
--          (NVIM_PROFILE=minimal)
-- vscode   inside vscode-neovim, which sets vim.g.vscode: the editing basics
--          and text-editing plugins; VS Code draws everything else

vim.loader.enable()

local vscode = vim.g.vscode ~= nil
local minimal = vim.env.NVIM_PROFILE == "minimal"
local full = not (vscode or minimal)

vim.g.mapleader = " "
vim.g.maplocalleader = ","

-- Python, Ruby, Node and Perl plugins are not used.
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0

vim.o.ignorecase = true
vim.o.smartcase = true

-- A plain yank also goes to the system clipboard; deletes and changes do not.
vim.api.nvim_create_autocmd("TextYankPost", {
	group = vim.api.nvim_create_augroup("dotfiles_yank", { clear = true }),
	callback = function()
		local event = vim.v.event
		if event.operator == "y" and event.regname == "" then
			vim.fn.setreg("+", event.regcontents, event.regtype)
		end
	end,
})

require("dotfiles.keymaps").setup({ vscode = vscode, full = full })

local plugins = require("dotfiles.plugins")

if vscode then
	if not minimal and plugins.load(plugins.editing) then
		require("dotfiles.editor").setup({ full = false })
	end
	return
end

-- Over SSH the system clipboard is the terminal's, reached with OSC 52.
if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
	vim.g.clipboard = "osc52"
end

local opt = vim.opt
opt.background = "dark"
opt.number = true
opt.relativenumber = true
opt.confirm = true
opt.undofile = true
opt.undolevels = 1000000
opt.mouse = "a"
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.shiftround = true
opt.autoindent = true
opt.smartindent = true
opt.formatoptions = "jcroqlnt"
opt.inccommand = "nosplit"
opt.grepprg = "rg --vimgrep"
opt.grepformat = "%f:%l:%c:%m"
opt.cursorline = true
opt.signcolumn = "yes"
opt.ruler = true
opt.laststatus = full and 3 or 2
opt.termguicolors = true
opt.showmode = false
opt.scrolloff = 4
opt.sidescrolloff = 8
opt.splitbelow = true
opt.splitright = true
opt.splitkeep = "screen"
opt.wrap = false
opt.linebreak = true
opt.foldmethod = "indent"
opt.foldlevel = 99
opt.virtualedit = "block"
opt.wildmode = "longest:full,full"

if full then
	-- Project-local .nvim.lua, each trusted once (:help 'exrc').
	opt.exrc = true
	opt.secure = true
	opt.textwidth = 80
	opt.colorcolumn = "80"
	opt.winminwidth = 5
	opt.list = false
	opt.foldtext = "v:lua.vim.fn.getline(v:foldstart) .. ' ...'"
	opt.jumpoptions = "view"

	if plugins.load(plugins.full) then
		require("dotfiles.editor").setup({ full = true })
		require("dotfiles.lsp").setup()
	end
end

-- The dotfiles' nostalgia mode: while the file below exists, Neovim uses the
-- Borland colors. `ghostty-nostalgia` creates it and `ghostty-modern` removes
-- it, then both send SIGUSR1 to every Neovim.
local state_home = vim.env.XDG_STATE_HOME or vim.fs.joinpath(vim.env.HOME, ".local", "state")
local nostalgia_file = vim.fs.joinpath(state_home, "dotfiles", "nostalgia")

local function apply_colors()
	if vim.fn.filereadable(nostalgia_file) == 1 then
		-- The minimal profile installs no plugins; it uses the colors when the
		-- full profile installed them.
		if full or pcall(vim.cmd.packadd, "vim-colors-modern-borland") then
			vim.g.BorlandStyle = "classic"
			if pcall(vim.cmd.colorscheme, "modern-borland") then
				return
			end
		end
	end
	vim.g.BorlandStyle = nil
	if not (full and pcall(vim.cmd.colorscheme, "gruvbox")) then
		vim.cmd.colorscheme("default")
	end
end

apply_colors()
vim.api.nvim_create_autocmd("Signal", {
	pattern = "SIGUSR1",
	callback = apply_colors,
	desc = "Reload the dotfiles visual mode",
})

-- Neovide's paste key puts the system clipboard, as in Ghostty. Neovide also
-- attaches to Neovim on other machines (`neovide --server`), so every
-- terminal profile sets it.
if vim.g.neovide then
	local paste = vim.fn.has("mac") == 1 and "<D-v>" or "<C-S-v>"
	vim.keymap.set("n", paste, '"+p', { desc = "Paste from system clipboard" })
	vim.keymap.set("v", paste, '"+p', { desc = "Paste from system clipboard" })
	vim.keymap.set("i", paste, "<C-r>+", { desc = "Paste from system clipboard" })
end
