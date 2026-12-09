-- Language tooling: language servers, completion, formatting and linting
-- with the tools in dotfiles.languages that are on PATH, plus Rust and Typst.
local M = {}

-- conform.nvim formatters and nvim-lint linters named other than their
-- executable.
local tool_executables = {
	golangcilint = "golangci-lint",
	ruff_fix = "ruff",
	ruff_format = "ruff",
	ruff_organize_imports = "ruff",
}

-- nvim-lspconfig starts these through a function, which prefers a project's
-- node_modules/.bin copy, so their configs name no executable.
local server_executables = {
	cssls = "vscode-css-language-server",
	eslint = "vscode-eslint-language-server",
	html = "vscode-html-language-server",
	jsonls = "vscode-json-language-server",
	yamlls = "yaml-language-server",
}

function M.executable(tool)
	return tool_executables[tool] or tool
end

-- The executable of language server `name`, or nil when its configuration
-- starts it some other way.
function M.server_executable(name)
	if server_executables[name] then
		return server_executables[name]
	end
	local cmd = (vim.lsp.config[name] or {}).cmd
	return type(cmd) == "table" and cmd[1] or nil
end

-- Language servers: nvim-lspconfig's configurations with the settings in
-- dotfiles.languages, each enabled when its command is on PATH.
local function servers()
	vim.filetype.add({ extension = { mdx = "mdx" } })
	vim.treesitter.language.register("markdown", "mdx")

	vim.diagnostic.config({ virtual_text = false }) -- tiny-inline-diagnostic draws them
	require("tiny-inline-diagnostic").setup({
		preset = "minimal",
		options = { overwrite_events = { "LspAttach", "DiagnosticChanged" } },
	})

	local function available(name)
		local executable = M.server_executable(name)
		return executable ~= nil and vim.fn.executable(executable) == 1
	end

	for _, language in ipairs(require("dotfiles.languages")) do
		for name, settings in pairs(language.servers or {}) do
			if next(settings) then
				vim.lsp.config(name, settings)
			end
			if available(name) then
				vim.lsp.enable(name)
			end
		end
	end

	vim.api.nvim_create_autocmd("LspAttach", {
		group = vim.api.nvim_create_augroup("lsp_setup", { clear = true }),
		callback = function(event)
			local client = vim.lsp.get_client_by_id(event.data.client_id)
			if client and client:supports_method("textDocument/inlayHint") then
				vim.lsp.inlay_hint.enable(true, { bufnr = event.buf })
			end
			local function map(mode, lhs, rhs, desc)
				vim.keymap.set(mode, lhs, rhs, { buffer = event.buf, desc = desc })
			end
			map("n", "K", vim.lsp.buf.hover, "LSP Hover")
			map("n", "gd", vim.lsp.buf.definition, "Goto Definition")
			map("n", "gD", vim.lsp.buf.declaration, "Goto Declaration")
			map("n", "gr", vim.lsp.buf.references, "List References")
			map("n", "gi", vim.lsp.buf.implementation, "Goto Implementation")
			map("n", "gt", vim.lsp.buf.type_definition, "Type Definition")
			map("n", "<leader>cr", vim.lsp.buf.rename, "Rename Symbol")
			map("i", "<C-k>", vim.lsp.buf.signature_help, "Signature Help")
		end,
	})

	vim.keymap.set("n", "<leader>ca", function()
		require("tiny-code-action").code_action()
	end, { desc = "Code Action" })

	require("refjump").setup({ keymaps = { next = "]]", prev = "[[" } })
	require("lsp-file-operations").setup({})

	vim.api.nvim_create_user_command("LspInfo", function()
		local clients = vim.lsp.get_clients({ bufnr = 0 })
		if #clients == 0 then
			return vim.notify("No LSP clients attached", vim.log.levels.WARN)
		end
		local lines = { "LSP clients attached to this buffer:", "" }
		for _, client in ipairs(clients) do
			table.insert(lines, ("  %s (id: %d)"):format(client.name, client.id))
			table.insert(lines, ("    root: %s"):format(client.root_dir or "none"))
			table.insert(lines, "")
		end
		vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
	end, { desc = "Show LSP info for current buffer" })

	vim.api.nvim_create_user_command("LspLog", function()
		vim.cmd.edit(vim.lsp.get_log_path())
	end, { desc = "Open LSP log file" })

	vim.api.nvim_create_user_command("LspRestart", function()
		for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
			local name = client.name
			vim.lsp.stop_client(client.id)
			vim.defer_fn(function()
				vim.lsp.enable(name)
			end, 500)
		end
	end, { desc = "Restart LSP clients for current buffer" })
end

-- Formatting on save and linting, and the 'textwidth' of each language.
local function formatting()
	-- Adds the tools of `by_ft` that are on PATH to `into`.
	local function add_available(into, by_ft)
		for ft, tools in pairs(by_ft or {}) do
			local found = vim.tbl_filter(function(tool)
				return vim.fn.executable(M.executable(tool)) == 1
			end, tools)
			if #found > 0 then
				into[ft] = found
			end
		end
	end

	local formatters_by_ft, linters_by_ft = {}, {}
	local width = vim.api.nvim_create_augroup("editor_width", { clear = true })
	for _, language in ipairs(require("dotfiles.languages")) do
		add_available(formatters_by_ft, language.formatters)
		add_available(linters_by_ft, language.linters)
		if language.textwidth then
			vim.api.nvim_create_autocmd("FileType", {
				group = width,
				pattern = language.name,
				callback = function()
					vim.opt_local.colorcolumn = tostring(language.textwidth)
					vim.opt_local.textwidth = language.textwidth
				end,
			})
		end
	end

	require("conform").setup({
		formatters_by_ft = formatters_by_ft,
		formatters = { typstyle = { append_args = { "--wrap-text" } } },
		format_on_save = { lsp_format = "fallback", timeout_ms = 500 },
	})
	vim.keymap.set("n", "<leader>cf", function()
		require("conform").format({ async = true, lsp_format = "fallback", timeout_ms = 500 })
	end, { desc = "Format file" })

	require("lint").linters_by_ft = linters_by_ft
	vim.api.nvim_create_autocmd({ "BufWritePost", "BufReadPost", "InsertLeave" }, {
		group = vim.api.nvim_create_augroup("dotfiles_lint", { clear = true }),
		callback = function()
			require("lint").try_lint()
		end,
	})
end

-- rustaceanvim runs rust-analyzer (from rustup's toolchain on PATH), and
-- crates.nvim edits Cargo.toml.
local function rust()
	vim.g.rustaceanvim = {
		server = {
			on_attach = function(_, bufnr)
				vim.keymap.set("n", "<leader>cR", function()
					vim.cmd.RustLsp("codeAction")
				end, { buffer = bufnr, desc = "Code Action" })
				vim.keymap.set("n", "<leader>dr", function()
					vim.cmd.RustLsp("debuggables")
				end, { buffer = bufnr, desc = "Rust Debuggables" })
			end,
			default_settings = {
				["rust-analyzer"] = {
					cargo = { allFeatures = true, loadOutDirsFromCheck = true, buildScripts = { enable = true } },
					checkOnSave = true,
					diagnostics = { enable = true },
					procMacro = { enable = true },
					files = {
						exclude = {
							".direnv",
							".git",
							".jj",
							".github",
							".gitlab",
							"bin",
							"node_modules",
							"target",
							"venv",
							".venv",
						},
						watcher = "client",
					},
				},
			},
		},
	}

	require("crates").setup({
		lsp = { enabled = true, actions = true, completion = true, hover = true },
		completion = { crates = { enabled = true, max_results = 8, min_chars = 3 } },
	})
end

-- Typst: live preview in a browser, and pinning the main file.
local function typst()
	local wsl = vim.fn.has("wsl") == 1
	-- No screen beside this Neovim to open a browser on: over SSH, or on Linux
	-- without a display. WSL opens previews in Windows.
	local headless = vim.env.SSH_CONNECTION ~= nil
		or (vim.fn.has("linux") == 1 and not wsl and vim.env.DISPLAY == nil and vim.env.WAYLAND_DISPLAY == nil)

	require("typst-preview").setup({
		-- From PATH. The plugin would download any it is not given, at startup.
		dependencies_bin = { tinymist = "tinymist", websocat = "websocat" },
		-- The plugin's default on WSL is wslview, which few systems ship.
		open_cmd = wsl and "explorer.exe %s" or nil,
	})

	if headless then
		-- Serve the preview on the tailnet and report its URL for a browser on
		-- another machine. The address is looked up once a Typst buffer opens
		-- rather than on every startup.
		require("typst-preview.utils").visit = function(link)
			vim.notify("Typst preview: http://" .. link)
		end
		vim.api.nvim_create_autocmd("FileType", {
			pattern = "typst",
			once = true,
			callback = function()
				if vim.fn.executable("tailscale") == 0 then
					return
				end
				local out = vim.system({ "tailscale", "ip", "-4" }, { text = true }):wait()
				if out.code == 0 then
					require("typst-preview.config").opts.host = vim.trim(out.stdout)
				end
			end,
		})
	end

	vim.api.nvim_create_user_command("TypstPin", function()
		local client = vim.lsp.get_clients({ name = "tinymist" })[1]
		if not client then
			return vim.notify("tinymist not running!", vim.log.levels.ERROR)
		end
		client:request("workspace/executeCommand", {
			command = "tinymist.pinMain",
			arguments = { vim.api.nvim_buf_get_name(0) },
		}, function(err)
			vim.notify(
				err and ("error pinning: " .. err.message) or "successfully pinned",
				err and vim.log.levels.ERROR or vim.log.levels.INFO
			)
		end)
	end, {})
end

function M.setup()
	servers()
	-- The Lua fuzzy matcher needs no prebuilt binary, so it works on any
	-- machine.
	require("blink.cmp").setup({
		keymap = { preset = "enter" },
		appearance = { nerd_font_variant = "mono" },
		completion = { documentation = { auto_show = false } },
		sources = { default = { "lsp", "path", "snippets", "buffer" } },
		fuzzy = { implementation = "lua" },
	})
	formatting()
	rust()
	typst()
end

return M
