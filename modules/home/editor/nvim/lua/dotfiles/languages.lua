-- Language support, one entry per language as in the dotfiles'
-- languages.nix. Nothing here is installed: a language server, formatter or linter
-- is used when its executable is on PATH.
--
-- parsers     Tree-sitter parsers to build
-- servers     language servers (nvim-lspconfig names) and their settings
-- formatters  conform.nvim formatters by filetype
-- linters     nvim-lint linters by filetype
-- textwidth   'textwidth' and 'colorcolumn' for the filetype named `name`
return {
	{
		name = "c",
		parsers = { "c", "cpp", "glsl", "ninja" },
		servers = { clangd = {} },
	},
	{
		name = "config",
		parsers = { "css", "html", "json", "json5", "toml", "yaml" },
		servers = {
			cssls = {
				settings = {
					css = { validate = true, lint = { unknownAtRules = "ignore" } },
					scss = { validate = true },
					less = { validate = true },
				},
			},
			html = {},
			jsonls = { settings = { json = { format = { enable = true }, validate = { enable = true } } } },
			tombi = {},
			yamlls = {},
		},
		formatters = {
			html = { "prettier" },
			json = { "prettier" },
			toml = { "tombi" },
			yaml = { "yamlfmt" },
		},
		linters = { toml = { "tombi" } },
	},
	{
		name = "go",
		parsers = { "go", "gomod", "gosum", "gowork" },
		servers = {
			gopls = {
				settings = {
					gopls = {
						gofumpt = true,
						usePlaceholders = true,
						completeUnimported = true,
						staticcheck = true,
						semanticTokens = true,
						analyses = { nilness = true, unusedparams = true, unusedwrite = true, useany = true },
						hints = {
							assignVariableTypes = true,
							compositeLiteralFields = true,
							compositeLiteralTypes = true,
							constantValues = true,
							functionTypeParameters = true,
							parameterNames = true,
							rangeVariableTypes = true,
						},
					},
				},
			},
		},
		linters = { go = { "golangcilint" } },
	},
	{
		name = "haskell",
		parsers = { "haskell" },
		servers = { hls = {} },
	},
	{
		name = "javascript",
		parsers = { "javascript", "jsdoc", "tsx", "typescript" },
		servers = {
			vtsls = {
				settings = {
					typescript = {
						inlayHints = {
							parameterNames = { enabled = "literals" },
							parameterTypes = { enabled = true },
							variableTypes = { enabled = true },
							propertyDeclarationTypes = { enabled = true },
							functionLikeReturnTypes = { enabled = true },
							enumMemberValues = { enabled = true },
						},
						updateImportsOnFileMove = { enabled = "always" },
						suggest = { completeFunctionCalls = true },
					},
					javascript = {
						inlayHints = {
							parameterNames = { enabled = "all" },
							parameterTypes = { enabled = true },
							variableTypes = { enabled = true },
							propertyDeclarationTypes = { enabled = true },
							functionLikeReturnTypes = { enabled = true },
							enumMemberValues = { enabled = true },
						},
						updateImportsOnFileMove = { enabled = "always" },
						suggest = { completeFunctionCalls = true },
					},
					vtsls = {
						enableMoveToFileCodeAction = true,
						autoUseWorkspaceTsdk = true,
						experimental = { completion = { enableServerSideFuzzyMatch = true } },
					},
				},
			},
			eslint = {
				root_markers = {
					".eslintrc",
					".eslintrc.js",
					".eslintrc.cjs",
					".eslintrc.mjs",
					".eslintrc.json",
					".eslintrc.yaml",
					".eslintrc.yml",
					"eslint.config.js",
					"eslint.config.mjs",
					"eslint.config.cjs",
					"eslint.config.ts",
					"package.json",
				},
				settings = { workingDirectories = { mode = "auto" }, format = false },
			},
		},
		formatters = {
			javascript = { "prettier" },
			javascriptreact = { "prettier" },
			typescript = { "prettier" },
			typescriptreact = { "prettier" },
		},
	},
	{
		name = "lua",
		parsers = { "lua" },
		servers = {
			lua_ls = {
				settings = {
					Lua = {
						runtime = { version = "LuaJIT" },
						diagnostics = { globals = { "vim" } },
						telemetry = { enable = false },
					},
				},
			},
		},
		formatters = { lua = { "stylua" } },
	},
	{
		name = "markdown",
		parsers = { "markdown", "markdown_inline" },
		servers = { mdx_analyzer = {} },
		formatters = { mdx = { "prettier" } },
	},
	{
		name = "nix",
		parsers = { "nix" },
		servers = { nixd = {} },
		formatters = { nix = { "nixfmt" } },
	},
	{
		name = "python",
		parsers = { "python" },
		servers = {
			basedpyright = { settings = { basedpyright = { analysis = { typeCheckingMode = "standard" } } } },
			ruff = {},
		},
		formatters = { python = { "ruff_fix", "ruff_organize_imports", "ruff_format" } },
		textwidth = 88,
	},
	{
		-- rust-analyzer runs through rustaceanvim (dotfiles.lsp).
		name = "rust",
		parsers = { "ron", "rust" },
		formatters = { rust = { "rustfmt" } },
		textwidth = 100,
	},
	{
		name = "shell",
		parsers = { "bash" },
		formatters = { sh = { "shfmt" } },
		linters = { sh = { "shellcheck" } },
	},
	{
		name = "typst",
		parsers = { "typst" },
		servers = { tinymist = { settings = { formatterMode = "typstyle" } } },
		formatters = { typst = { "typstyle" } },
	},
	{
		name = "zig",
		parsers = { "zig" },
		servers = { zls = {} },
		textwidth = 100,
	},
}
