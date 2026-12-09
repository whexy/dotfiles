# Nixvim module (not a Home Manager module) with what only VS Code's Neovim
# needs. VS Code draws the explorer, tabs, pickers, completion, diagnostics
# and LSP UI itself, so the development profile's keys for those plugins run
# the matching VS Code commands here instead.
let
  vscodeAction = mode: key: command: desc: {
    inherit mode key;
    action.__raw = "function() require('vscode').action('${command}') end";
    options.desc = desc;
  };
  lspKey = key: method: desc: {
    mode = "n";
    inherit key;
    # vscode-neovim replaces vim.lsp.buf with VS Code's language features.
    action.__raw = "function() vim.lsp.buf.${method}() end";
    options.desc = desc;
  };
in
{
  # Neovim's own provider needs wl-copy or pbcopy beside the extension host,
  # which a Remote-SSH host lacks; VS Code's clipboard API reaches the
  # machine VS Code runs on.
  extraConfigLuaPre = "vim.g.clipboard = vim.g.vscode_clipboard";

  keymaps = [
    {
      mode = "n";
      key = "<esc>";
      action = "<cmd>noh<cr><esc>";
      options.desc = "Escape and Clear hlsearch";
    }

    # Bufferline and buffer deletion: VS Code's editor tabs.
    (vscodeAction "n" "<S-h>" "workbench.action.previousEditorInGroup" "Prev Buffer")
    (vscodeAction "n" "<S-l>" "workbench.action.nextEditorInGroup" "Next Buffer")
    (vscodeAction "n" "<leader>bd" "workbench.action.closeActiveEditor" "Delete Buffer")
    (vscodeAction "n" "<leader>bo" "workbench.action.closeOtherEditors" "Delete Other Buffers")
    (vscodeAction "n" "<leader>fn" "workbench.action.files.newUntitledFile" "New File")

    # Neo-tree and Telescope: VS Code's explorer, Quick Open and search.
    (vscodeAction "n" "<leader>e" "workbench.view.explorer" "Explorer")
    (vscodeAction "n" "<leader><space>" "workbench.action.quickOpen" "Find files")
    (vscodeAction "n" "<leader>/" "workbench.action.findInFiles" "Grep in files")
    (vscodeAction "n" "<leader>," "workbench.action.showAllEditorsByMostRecentlyUsed" "Switch buffers")
    (vscodeAction "n" "]q" "search.action.focusNextSearchResult" "Next Search Result")
    (vscodeAction "n" "[q" "search.action.focusPreviousSearchResult" "Previous Search Result")

    # LSP, formatting and diagnostics: VS Code's language features.
    (lspKey "gr" "references" "List References")
    (lspKey "gi" "implementation" "Goto Implementation")
    (lspKey "gt" "type_definition" "Type Definition")
    (lspKey "<leader>cr" "rename" "Rename Symbol")
    (vscodeAction "n" "<leader>ca" "editor.action.quickFix" "Code Action")
    (vscodeAction "n" "<leader>cf" "editor.action.formatDocument" "Format file")
    (vscodeAction "x" "<leader>cf" "editor.action.formatSelection" "Format selection")
    (vscodeAction "n" "<leader>cd" "editor.action.showHover" "Line Diagnostics")
    (vscodeAction "n" "]d" "editor.action.marker.next" "Next Diagnostic")
    (vscodeAction "n" "[d" "editor.action.marker.prev" "Prev Diagnostic")
    (vscodeAction "n" "<leader>xq" "workbench.actions.view.problems" "Problems")
  ];
}
