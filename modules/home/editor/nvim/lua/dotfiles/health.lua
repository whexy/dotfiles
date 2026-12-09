-- :checkhealth dotfiles: which external tools this machine has. Languages
-- are optional, so a missing server, formatter or linter is not an error.
local M = {}

local health = vim.health

local function found(name)
	return vim.fn.executable(name) == 1
end

function M.check()
	health.start("dotfiles: profile")
	health.info(
		("Profile: %s (NVIM_PROFILE=%s)"):format(
			vim.g.vscode ~= nil and "vscode" or vim.env.NVIM_PROFILE == "minimal" and "minimal" or "full",
			vim.env.NVIM_PROFILE or ""
		)
	)
	health.info("Config: " .. vim.fn.stdpath("config"))

	health.start("dotfiles: required tools")
	for _, tool in ipairs({ "git", "rg" }) do
		if found(tool) then
			health.ok(tool)
		else
			health.warn(tool .. " not on PATH", tool == "git" and "vim.pack installs plugins with git" or nil)
		end
	end
	local editor = require("dotfiles.editor")
	if editor.can_build() then
		health.ok("tree-sitter and a C compiler, to build parsers")
	else
		health.warn(
			"Cannot build Tree-sitter parsers",
			"Install the tree-sitter CLI (0.26.1 or later) and a C compiler (cc, or $CC)"
		)
	end

	health.start("dotfiles: language tools on PATH")
	local executable = require("dotfiles.lsp").executable
	for _, language in ipairs(require("dotfiles.languages")) do
		local present, missing = {}, {}
		local function add(name)
			local list = found(name) and present or missing
			if not vim.list_contains(list, name) then
				table.insert(list, name)
			end
		end
		for server in pairs(language.servers or {}) do
			local name = require("dotfiles.lsp").server_executable(server)
			if name then
				add(name)
			end
		end
		for _, by_ft in ipairs({ language.formatters or {}, language.linters or {} }) do
			for _, tools in pairs(by_ft) do
				for _, tool in ipairs(tools) do
					add(executable(tool))
				end
			end
		end
		local report = #missing == 0 and health.ok or health.info
		report(
			("%s: %s%s"):format(
				language.name,
				#present > 0 and table.concat(present, ", ") or "none found",
				#missing > 0 and ("; missing " .. table.concat(missing, ", ")) or ""
			)
		)
	end
end

return M
