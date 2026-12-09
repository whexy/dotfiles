-- Plugins, installed by Neovim's own plugin manager (:help vim.pack) at the
-- revisions in nvim-pack-lock.json beside init.lua.
--
-- A `version` here is what `:packupdate` moves a plugin to: a branch, or a
-- range of release tags. Without one it follows the default branch. The
-- lockfile, not `version`, decides what is installed.
local M = {}

local function gh(repo)
	return "https://github.com/" .. repo
end
local releases = vim.version.range("*")

-- Text-editing plugins, which also run under vscode-neovim.
M.editing = {
	{ src = gh("nvim-treesitter/nvim-treesitter"), version = "main" },
	{ src = gh("nvim-treesitter/nvim-treesitter-textobjects"), version = "main" },
	{ src = gh("folke/flash.nvim") },
	{ src = gh("nvim-mini/mini.ai"), version = releases },
	{ src = gh("nvim-mini/mini.surround"), version = releases },
}

M.full = vim.list_extend(vim.deepcopy(M.editing), {
	-- Shared libraries
	{ src = gh("nvim-lua/plenary.nvim") },
	{ src = gh("MunifTanjim/nui.nvim"), version = releases },
	{ src = gh("nvim-tree/nvim-web-devicons") },

	-- Interface
	{ src = gh("ellisonleao/gruvbox.nvim") },
	{ src = gh("letorbi/vim-colors-modern-borland") },
	{ src = gh("nvim-lualine/lualine.nvim") },
	{ src = gh("akinsho/bufferline.nvim"), version = releases },
	{ src = gh("nvim-neo-tree/neo-tree.nvim"), version = releases },
	{ src = gh("folke/which-key.nvim") },
	{ src = gh("nvim-telescope/telescope.nvim") },
	{ src = gh("lukas-reineke/indent-blankline.nvim"), version = releases },
	{ src = gh("glacambre/firenvim"), version = releases },

	-- Editing
	{ src = gh("gbprod/yanky.nvim") },
	{ src = gh("m4xshen/hardtime.nvim"), version = releases },

	-- Language tooling
	{ src = gh("neovim/nvim-lspconfig"), version = releases },
	{ src = gh("rafamadriz/friendly-snippets") },
	{ src = gh("saghen/blink.cmp"), version = vim.version.range("1") },
	{ src = gh("stevearc/conform.nvim") },
	{ src = "https://codeberg.org/mfussenegger/nvim-lint" },
	{ src = gh("rachartier/tiny-inline-diagnostic.nvim") },
	{ src = gh("rachartier/tiny-code-action.nvim") },
	{ src = gh("mawkler/refjump.nvim") },
	{ src = gh("antosha417/nvim-lsp-file-operations"), version = releases },
	{ src = gh("mrcjkb/rustaceanvim"), version = releases },
	{ src = gh("saecki/crates.nvim") },
	{ src = gh("chomosuke/typst-preview.nvim"), version = releases },
})

local function lockfile()
	local ok, path = pcall(function()
		return vim.go.packlockfile -- Neovim 0.13+
	end)
	if ok and path ~= "" then
		return path
	end
	return vim.fs.joinpath(vim.fn.stdpath("config"), "nvim-pack-lock.json")
end

local function plugin_dir()
	return vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt")
end

local function read(path)
	local file = io.open(path, "r")
	if not file then
		return nil
	end
	local text = file:read("*a")
	file:close()
	return text
end

-- Brings installed plugins to the lockfile before vim.pack reads it.
--
-- vim.pack installs what the lockfile lists but leaves a plugin already on
-- disk at whatever revision it has, so a lockfile that changed underneath it
-- (a dotfiles switch, or :connect copying a newer config to a remote) would
-- otherwise not take effect. It also adopts a plugin directory the lockfile
-- does not list by rewriting the lockfile, which fails when the config is
-- read-only. Such directories are vim.pack's own (`:packdel` leftovers), so
-- removing them loses nothing; vim.pack then reinstalls at the locked
-- revision. A plugin checked out on a branch is left alone.
local function reconcile()
	local text = read(lockfile())
	local ok, lock = pcall(vim.json.decode, text or "")
	if not (ok and type(lock) == "table" and type(lock.plugins) == "table") then
		return
	end
	local dir = plugin_dir()
	for name, kind in vim.fs.dir(dir) do
		local path = vim.fs.joinpath(dir, name)
		local locked = lock.plugins[name]
		local head = kind == "directory" and vim.trim(read(vim.fs.joinpath(path, ".git", "HEAD")) or "")
		local stale = not locked or (head and head:match("^%x+$") and head ~= locked.rev)
		if stale then
			vim.fs.rm(path, { recursive = true, force = true })
		end
	end
end

local function installed(specs)
	local dir = plugin_dir()
	for _, spec in ipairs(specs) do
		local name = spec.src:gsub("%.git$", ""):match("[^/]+$")
		if not vim.uv.fs_stat(vim.fs.joinpath(dir, name)) then
			return false
		end
	end
	return true
end

-- Installs and loads `specs`. Returns whether all of them loaded, so that a
-- machine without git or network still gets the rest of the configuration.
function M.load(specs)
	vim.api.nvim_create_autocmd("PackChanged", {
		group = vim.api.nvim_create_augroup("dotfiles_pack", { clear = true }),
		callback = function(event)
			local data = event.data
			if data.spec.name == "nvim-treesitter" and data.kind == "update" then
				if not data.active then
					vim.cmd.packadd("nvim-treesitter")
				end
				vim.cmd("TSUpdate")
			end
		end,
	})
	reconcile()
	local ok, err = pcall(vim.pack.add, specs, { confirm = false })
	if ok and installed(specs) then
		return true
	end
	vim.schedule(function()
		vim.notify(
			"Plugins are not installed"
				.. (ok and "" or (": " .. tostring(err)))
				.. "\nRunning without them; see :checkhealth vim.pack",
			vim.log.levels.WARN
		)
	end)
	return false
end

return M
