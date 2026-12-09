-- Keymaps that need no plugin. Plugins' keymaps are set where they are set up.
local M = {}

local map = vim.keymap.set

-- What only vscode-neovim needs. VS Code draws the explorer, tabs, pickers,
-- completion, diagnostics and LSP UI itself, so the full profile's keys for
-- those plugins run the matching VS Code commands here instead.
local function vscode()
	-- Neovim's own provider needs wl-copy or pbcopy beside the extension host,
	-- which a Remote-SSH host lacks; VS Code's clipboard API reaches the machine
	-- VS Code runs on.
	vim.g.clipboard = vim.g.vscode_clipboard

	local function action(mode, lhs, command, desc)
		map(mode, lhs, function()
			require("vscode").action(command)
		end, { desc = desc })
	end

	-- vscode-neovim replaces vim.lsp.buf with VS Code's language features.
	local function lsp(lhs, method, desc)
		map("n", lhs, function()
			vim.lsp.buf[method]()
		end, { desc = desc })
	end

	map("n", "<esc>", "<cmd>noh<cr><esc>", { desc = "Escape and Clear hlsearch" })

	-- Bufferline and buffer deletion: VS Code's editor tabs.
	action("n", "<S-h>", "workbench.action.previousEditorInGroup", "Prev Buffer")
	action("n", "<S-l>", "workbench.action.nextEditorInGroup", "Next Buffer")
	action("n", "<leader>bd", "workbench.action.closeActiveEditor", "Delete Buffer")
	action("n", "<leader>bo", "workbench.action.closeOtherEditors", "Delete Other Buffers")
	action("n", "<leader>fn", "workbench.action.files.newUntitledFile", "New File")

	-- Neo-tree and Telescope: VS Code's explorer, Quick Open and search.
	action("n", "<leader>e", "workbench.view.explorer", "Explorer")
	action("n", "<leader><space>", "workbench.action.quickOpen", "Find files")
	action("n", "<leader>/", "workbench.action.findInFiles", "Grep in files")
	action("n", "<leader>,", "workbench.action.showAllEditorsByMostRecentlyUsed", "Switch buffers")
	action("n", "]q", "search.action.focusNextSearchResult", "Next Search Result")
	action("n", "[q", "search.action.focusPreviousSearchResult", "Previous Search Result")

	-- LSP, formatting and diagnostics: VS Code's language features.
	lsp("gr", "references", "List References")
	lsp("gi", "implementation", "Goto Implementation")
	lsp("gt", "type_definition", "Type Definition")
	lsp("<leader>cr", "rename", "Rename Symbol")
	action("n", "<leader>ca", "editor.action.quickFix", "Code Action")
	action("n", "<leader>cf", "editor.action.formatDocument", "Format file")
	action("x", "<leader>cf", "editor.action.formatSelection", "Format selection")
	action("n", "<leader>cd", "editor.action.showHover", "Line Diagnostics")
	action("n", "]d", "editor.action.marker.next", "Next Diagnostic")
	action("n", "[d", "editor.action.marker.prev", "Prev Diagnostic")
	action("n", "<leader>xq", "workbench.actions.view.problems", "Problems")
end

local function full()
	map("n", "<A-j>", "<cmd>execute 'move .+' . v:count1<cr>==", { desc = "Move Down" })
	map("n", "<A-k>", "<cmd>execute 'move .-' . (v:count1 + 1)<cr>==", { desc = "Move Up" })
	map("i", "<A-j>", "<esc><cmd>m .+1<cr>==gi", { desc = "Move Down" })
	map("i", "<A-k>", "<esc><cmd>m .-2<cr>==gi", { desc = "Move Up" })
	map("v", "<A-j>", ":<C-u>execute \"'<,'>move '>+\" . v:count1<cr>gv=gv", { desc = "Move Down" })
	map("v", "<A-k>", ":<C-u>execute \"'<,'>move '<-\" . (v:count1 + 1)<cr>gv=gv", { desc = "Move Up" })

	map("n", "<leader>bd", function()
		local current, alternate = vim.api.nvim_get_current_buf(), vim.fn.bufnr("#")
		vim.cmd(alternate > 0 and vim.api.nvim_buf_is_loaded(alternate) and "buffer #" or "bnext")
		vim.cmd("bdelete " .. current)
	end, { desc = "Delete Buffer" })
	map("n", "<leader>bo", function()
		local current = vim.api.nvim_get_current_buf()
		for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_loaded(buffer) and buffer ~= current then
				vim.cmd("bdelete " .. buffer)
			end
		end
	end, { desc = "Delete Other Buffers" })
	map("n", "<leader>bD", "<cmd>bd<cr>", { desc = "Delete Buffer and Window" })

	map("n", "n", "'Nn'[v:searchforward].'zv'", { expr = true, desc = "Next Search Result" })
	map({ "x", "o" }, "n", "'Nn'[v:searchforward]", { expr = true, desc = "Next Search Result" })
	map("n", "N", "'nN'[v:searchforward].'zv'", { expr = true, desc = "Prev Search Result" })
	map({ "x", "o" }, "N", "'nN'[v:searchforward]", { expr = true, desc = "Prev Search Result" })

	map("n", "<leader>cd", vim.diagnostic.open_float, { desc = "Line Diagnostics" })

	local function toggle_list(is_open, close, open)
		return function()
			local ok, err = pcall(is_open() and close or open)
			if not ok then
				vim.notify(err, vim.log.levels.ERROR)
			end
		end
	end
	map(
		"n",
		"<leader>xl",
		toggle_list(function()
			return vim.fn.getloclist(0, { winid = 0 }).winid ~= 0
		end, vim.cmd.lclose, vim.cmd.lopen),
		{ desc = "Location List" }
	)
	map(
		"n",
		"<leader>xq",
		toggle_list(function()
			return vim.fn.getqflist({ winid = 0 }).winid ~= 0
		end, vim.cmd.cclose, vim.cmd.copen),
		{ desc = "Quickfix List" }
	)

	local function diagnostic_jump(lhs, direction, severity, desc)
		map("n", lhs, function()
			vim.diagnostic.jump({ count = direction * vim.v.count1, severity = severity, float = true })
		end, { desc = desc })
	end
	local severity = vim.diagnostic.severity
	diagnostic_jump("]d", 1, nil, "Next Diagnostic")
	diagnostic_jump("[d", -1, nil, "Prev Diagnostic")
	diagnostic_jump("]e", 1, severity.ERROR, "Next Error")
	diagnostic_jump("[e", -1, severity.ERROR, "Prev Error")
	diagnostic_jump("]w", 1, severity.WARN, "Next Warning")
	diagnostic_jump("[w", -1, severity.WARN, "Prev Warning")

	map("n", "[q", "<cmd>cprev<cr>", { desc = "Previous Quickfix" })
	map("n", "]q", "<cmd>cnext<cr>", { desc = "Next Quickfix" })
	map("n", "<leader>K", "<cmd>norm! K<cr>", { desc = "Keywordprg" })
	map("n", "gco", "o<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add Comment Below" })
	map("n", "gcO", "O<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>", { desc = "Add Comment Above" })
	map("n", "<leader>fn", "<cmd>enew<cr>", { desc = "New File" })
	map("n", "<leader>qq", "<cmd>qa<cr>", { desc = "Quit All" })
	map("t", "<A-q>", "<C-\\><C-n>", { desc = "Escape terminal mode", remap = true })

	vim.api.nvim_create_user_command("Run", function(opts)
		local buffer = vim.api.nvim_create_buf(true, false)
		vim.api.nvim_buf_set_name(buffer, "Run Output")
		vim.cmd("botright split")
		vim.api.nvim_win_set_buf(0, buffer)
		local function append(_, data)
			if data then
				vim.api.nvim_buf_set_lines(buffer, -1, -1, false, data)
			end
		end
		vim.fn.jobstart(opts.args, { on_stdout = append, on_stderr = append })
	end, { nargs = "+", complete = "shellcmd" })
end

-- opts.vscode: under vscode-neovim; opts.full: the full profile.
function M.setup(opts)
	map("x", "<", "<gv")
	map("x", ">", ">gv")

	-- Recursive under vscode-neovim, so these reach its own <C-w> mappings.
	local function window(lhs, rhs, desc)
		map("n", lhs, rhs, { desc = desc, remap = opts.vscode })
	end
	window("<C-h>", "<C-W>h", "Go to Left Window")
	window("<C-j>", "<C-W>j", "Go to Lower Window")
	window("<C-k>", "<C-W>k", "Go to Upper Window")
	window("<C-l>", "<C-W>l", "Go to Right Window")
	window("<leader>-", "<C-W>s", "Split Window Below")
	window("<leader>|", "<C-W>v", "Split Window Right")
	window("<leader>wd", "<C-W>c", "Delete Window")

	if opts.vscode then
		return vscode()
	end

	map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true, desc = "Down" })
	map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true, desc = "Up" })

	-- <C-l> moves between windows, so normal-mode <Esc> also clears the
	-- multicursors Neovim's default <C-l> would. Insert mode keeps them: leaving
	-- insert must not end a multicursor edit.
	map({ "i", "n", "s" }, "<esc>", function()
		vim.cmd("noh")
		if vim.fn.mode() == "n" then
			vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)
		end
		return "<esc>"
	end, { expr = true, desc = "Escape and Clear Highlights and Cursors" })

	map({ "i", "x", "n", "s" }, "<C-s>", "<cmd>w<cr><esc>", { desc = "Save File" })

	if opts.full then
		full()
	end
end

return M
