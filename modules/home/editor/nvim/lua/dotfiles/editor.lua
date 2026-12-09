-- Editor plugins: Tree-sitter, text editing, the interface, and editing aids.
local M = {}

-- Tree-sitter parsers, built from source by nvim-treesitter at the revisions
-- its locked version names. Building one needs the `tree-sitter` CLI and a C
-- compiler on PATH (:checkhealth dotfiles).

-- Parsers whose queries ship with Neovim too: nvim-treesitter's own queries
-- take precedence, so their parsers come from it as well.
local core = { "c", "lua", "markdown", "markdown_inline", "query", "vim", "vimdoc" }

function M.parsers()
	local list = vim.list_extend({ "regex" }, core)
	for _, language in ipairs(require("dotfiles.languages")) do
		vim.list_extend(list, language.parsers or {})
	end
	table.sort(list)
	return vim.fn.uniq(list)
end

function M.can_build()
	return vim.fn.executable("tree-sitter") == 1 and (vim.fn.executable(vim.env.CC or "cc") == 1)
end

local function install_missing()
	local ts = require("nvim-treesitter")
	local installed = ts.get_installed("parsers")
	local missing = vim.tbl_filter(function(parser)
		return not vim.list_contains(installed, parser)
	end, M.parsers())
	if #missing == 0 then
		return
	end
	if not M.can_build() then
		vim.schedule(function()
			vim.notify(
				("Tree-sitter parsers not built (%s): needs `tree-sitter` and a C compiler, see :checkhealth dotfiles"):format(
					table.concat(missing, ", ")
				),
				vim.log.levels.WARN
			)
		end)
		return
	end
	ts.install(missing)
end

-- `features` turns on highlighting, indentation and folding; VS Code draws
-- those itself.
local function treesitter(features)
	require("nvim-treesitter").setup({})
	install_missing()

	if not features then
		return
	end

	vim.api.nvim_create_autocmd("FileType", {
		group = vim.api.nvim_create_augroup("dotfiles_treesitter", { clear = true }),
		callback = function(args)
			local buf = args.buf
			local lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype)
			if not lang or not vim.treesitter.language.add(lang) then
				return
			end
			local function has(query)
				return vim.treesitter.query.get(lang, query) ~= nil
			end
			local function undo(command)
				vim.b[buf].undo_ftplugin = (vim.b[buf].undo_ftplugin and vim.b[buf].undo_ftplugin .. " | " or "")
					.. command
			end
			if has("highlights") then
				vim.treesitter.start(buf, lang)
				undo(("call v:lua.vim.treesitter.stop(%d)"):format(buf))
			end
			if has("indents") then
				vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
				undo("setlocal indentexpr<")
			end
			if has("folds") then
				vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
				vim.wo[0][0].foldmethod = "expr"
				undo("setlocal foldexpr< foldmethod<")
			end
		end,
	})
end

-- Text-editing plugins. They work on buffer text alone, so they behave the
-- same under vscode-neovim.
local function editing()
	require("flash").setup({})
	vim.keymap.set({ "n", "x", "o" }, "s", function()
		require("flash").jump()
	end, { desc = "Flash" })
	vim.keymap.set({ "n", "x", "o" }, "S", function()
		require("flash").treesitter()
	end, { desc = "Flash Treesitter" })

	local ai = require("mini.ai")
	ai.setup({
		n_lines = 500,
		custom_textobjects = {
			o = ai.gen_spec.treesitter({
				a = { "@block.outer", "@conditional.outer", "@loop.outer" },
				i = { "@block.inner", "@conditional.inner", "@loop.inner" },
			}),
			f = ai.gen_spec.treesitter({ a = "@function.outer", i = "@function.inner" }),
			c = ai.gen_spec.treesitter({ a = "@class.outer", i = "@class.inner" }),
			t = { "<([%p%w]-)%f[^<%w][^<>]->.-</%1>", "^<.->().*()</[^/]->$" },
			d = { "%f[%d]%d+" },
			u = ai.gen_spec.function_call(),
			U = ai.gen_spec.function_call({ name_pattern = "[%w_]" }),
		},
	})

	require("mini.surround").setup({
		mappings = {
			add = "gsa",
			delete = "gsd",
			find = "gsf",
			find_left = "gsF",
			highlight = "gsh",
			replace = "gsr",
			update_n_lines = "gsn",
		},
	})

	local move = require("nvim-treesitter-textobjects.move")
	local moves = {
		goto_next_start = { ["]f"] = "@function.outer", ["]c"] = "@class.outer", ["]a"] = "@parameter.inner" },
		goto_next_end = { ["]F"] = "@function.outer", ["]C"] = "@class.outer", ["]A"] = "@parameter.inner" },
		goto_previous_start = { ["[f"] = "@function.outer", ["[c"] = "@class.outer", ["[a"] = "@parameter.inner" },
		goto_previous_end = { ["[F"] = "@function.outer", ["[C"] = "@class.outer", ["[A"] = "@parameter.inner" },
	}
	for method, mappings in pairs(moves) do
		for key, query in pairs(mappings) do
			vim.keymap.set({ "n", "x", "o" }, key, function()
				move[method](query, "textobjects")
			end, { silent = true, desc = ("TS %s (%s)"):format(method, query) })
		end
	end
end

-- Interface: colors, status and buffer lines, file tree, pickers, and
-- Firenvim in the browser.
local function ui()
	local map = vim.keymap.set

	require("gruvbox").setup({})
	require("nvim-web-devicons").setup({})
	require("lualine").setup({})

	local function delete_buffer(bufnr)
		vim.cmd("bdelete " .. bufnr)
	end
	require("bufferline").setup({
		options = {
			close_command = delete_buffer,
			right_mouse_command = delete_buffer,
			diagnostics = "nvim_lsp",
			always_show_bufferline = true,
			diagnostics_indicator = function(_, _, diag)
				return (diag.error and " E" .. diag.error .. " " or "") .. (diag.warning and " W" .. diag.warning or "")
			end,
			offsets = {
				{ filetype = "neo-tree", text = "Neo-tree", highlight = "Directory", text_align = "left" },
			},
		},
	})
	map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Prev Buffer" })
	map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next Buffer" })
	map("n", "<leader>bp", "<cmd>BufferLineTogglePin<cr>", { desc = "Toggle Pin" })
	map("n", "<leader>bP", "<cmd>BufferLineGroupClose ungrouped<cr>", { desc = "Delete Non-Pinned Buffers" })

	require("neo-tree").setup({
		source_selector = { winbar = true },
		filesystem = {
			follow_current_file = { enabled = true },
			filtered_items = { visible = true },
			use_libuv_file_watcher = true,
		},
	})
	map("n", "<leader>e", function()
		require("neo-tree.command").execute({ toggle = true, dir = vim.uv.cwd() })
	end, { desc = "Explorer NeoTree (cwd)" })

	require("which-key").setup({})
	map("n", "<leader>?", function()
		require("which-key").show({ global = false })
	end, { desc = "Buffer Local Keymaps" })

	require("telescope").setup({})
	map("n", "<leader><space>", "<cmd>Telescope find_files<cr>", { desc = "Find files" })
	map("n", "<leader>/", "<cmd>Telescope live_grep<cr>", { desc = "Grep in files" })
	map(
		"n",
		"<leader>,",
		"<cmd>Telescope buffers sort_mru=true sort_lastused=true ignore_current_buffer=true<cr>",
		{ desc = "Switch buffers" }
	)
	map("n", "<leader>:", "<cmd>Telescope command_history<cr>", { desc = "Command History" })

	require("ibl").setup({
		indent = { char = "|", tab_char = "|" },
		scope = { show_start = false, show_end = false },
		exclude = { filetypes = { "help" } },
	})

	-- Firenvim's browser extension takes over a text field only when asked.
	vim.g.firenvim_config = {
		localSettings = {
			[".*"] = {
				takeover = "never",
				selector = 'textarea:not([readonly],[aria-readonly]),div[role="textbox"],[contenteditable="true"]',
			},
		},
	}
	if vim.g.started_by_firenvim then
		vim.o.guifont = "FiraCode Nerd Font:h14"
	end
end

-- opts.full: the full profile; otherwise only what vscode-neovim needs.
function M.setup(opts)
	treesitter(opts.full)
	editing()
	if opts.full then
		ui()
		-- Editing aids of terminal Neovim: the yank ring and Hardtime's hints.
		require("yanky").setup({ system_clipboard = { sync_with_ring = false } })
		require("hardtime").setup({ disable_mouse = false })
	end
end

return M
