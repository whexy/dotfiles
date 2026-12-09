# VS Code as a Neovim front end. Settings and extensions are read-only store
# paths, so this module is their only source and the extensions listed here
# are the only ones VS Code can load locally.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}@args:
let
  cfg = config.dotfiles.editor;
  isWsl = args.osConfig.dotfiles.host.wsl or false;
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  platform = if isDarwin then "darwin" else "linux";
  # Ghostty's and Neovide's paste key.
  pasteKey = if isDarwin then "cmd+v" else "ctrl+shift+v";

  # The Nixvim profile's editing basics and editing plugins, without its LSP,
  # completion, and UI plugins, which duplicate VS Code. The wrapper loads the
  # init itself, since vscode-neovim passes no `-u` without an init path.
  #
  # The Tree-sitter grammars come from the Nixvim profile, so Neovim and its
  # plugins come from the profile's package set too: grammars built for one
  # nvim-treesitter do not necessarily load in another's Neovim.
  neovim =
    (inputs.nixvim.lib.evalNixvim {
      modules = [
        ./neovim-editing.nix
        (import ./neovim-core.nix { remapWindowKeys = true; })
        ./neovim-vscode.nix
        {
          nixpkgs.pkgs = pkgs;
          inherit (config.programs.nixvim) package;
          enableMan = false;
          luaLoader.enable = true;
          plugins.treesitter.grammarPackages = config.programs.nixvim.plugins.treesitter.grammarPackages;
        }
      ];
    }).config.build.package;
in
{
  config = lib.mkMerge [
    # vscode-neovim runs where the workspace is (see `remote.extensionKind`),
    # so it starts the Neovim of the machine whose files it edits, found on
    # that machine's PATH: VS Code takes the path from the local settings,
    # where a store path would name another machine's store.
    #
    # Windows' VS Code starts it through wsl.exe in local windows (`just
    # vscode-windows` writes those settings). vscode-neovim calls `wslpath`
    # from the WSL shell and from Neovim; NixOS-WSL links it only into /bin,
    # which NixOS keeps off PATH.
    (lib.mkIf cfg.vscode.neovim.enable {
      home.packages = [
        (pkgs.runCommand "nvim-vscode" { } ''
          mkdir -p $out/bin
          ln -s ${lib.getExe neovim} $out/bin/nvim-vscode
          ${lib.optionalString isWsl "ln -s /init $out/bin/wslpath"}
        '')
      ];
    })

    (lib.mkIf cfg.vscode.enable {
      programs.vscode = {
        enable = true;
        mutableExtensionsDir = false;
        profiles.default = {
          enableUpdateCheck = false;
          enableExtensionUpdateCheck = false;
          # Remote-SSH's extension pack (its config-file editing and Remote
          # Explorer) is listed too: VS Code cannot install it into the
          # read-only extensions directory.
          extensions = with pkgs.vscode-extensions; [
            asvetliakov.vscode-neovim
            ms-vscode-remote.remote-ssh
            ms-vscode-remote.remote-ssh-edit
            ms-vscode.remote-explorer
          ];
          # The paste key puts the system clipboard after the cursor, over the
          # selection, or at the cursor in Insert mode, as in Ghostty and
          # Neovide. VS Code's own paste would land before the cursor in Normal
          # mode, and on Linux it is Ctrl+V, which vscode-neovim hands to Neovim
          # as visual block.
          keybindings = [
            {
              key = pasteKey;
              command = "vscode-neovim.send";
              args = ''"+p'';
              when = "editorTextFocus && neovim.init && neovim.mode =~ /^(normal|visual)$/";
            }
            {
              key = pasteKey;
              command = "editor.action.clipboardPasteAction";
              when = "editorTextFocus && neovim.mode == insert";
            }
          ];
          userSettings = {
            # Copilot ships built in; these hide its chat, its sign-in prompts,
            # the first-run sign-in modal, and the secondary side bar that would
            # open empty without the chat.
            "chat.disableAIFeatures" = true;
            "workbench.welcomePage.experimentalOnboarding" = false;
            "workbench.secondarySideBar.defaultVisibility" = "hidden";
            "telemetry.telemetryLevel" = "off";
            "extensions.ignoreRecommendations" = true;
            "editor.lineNumbers" = "relative";
            # Neovim's scrolloff; vscode-neovim leaves scrolling to VS Code.
            "editor.cursorSurroundingLines" = 4;

            "vscode-neovim.neovimExecutablePaths.${platform}" = "nvim-vscode";
            # In a Remote-SSH window vscode-neovim runs on the remote, beside
            # the files, and Remote-SSH installs it there on connect.
            "remote.extensionKind"."asvetliakov.vscode-neovim" = [ "workspace" ];
            "remote.SSH.defaultExtensions" = [ "asvetliakov.vscode-neovim" ];
            # vscode-neovim does not declare Restricted Mode support, so VS Code
            # would disable it in every folder not yet trusted.
            "extensions.supportUntrustedWorkspaces"."asvetliakov.vscode-neovim".supported = true;
            # Its own extension host keeps Neovim's input handling from waiting
            # behind other extensions.
            "extensions.experimental.affinity"."asvetliakov.vscode-neovim" = 1;
          };
        };
      };
    })
  ];
}
