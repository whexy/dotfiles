# VS Code as a Neovim front end. Settings and extensions are read-only store
# paths, so this module is their only source and the extensions listed here
# are the only ones VS Code can load locally.
{
  config,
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
in
{
  config = lib.mkMerge [
    # vscode-neovim runs where the workspace is (see `remote.extensionKind`),
    # so it starts the `nvim` on PATH of the machine whose files it edits,
    # with that machine's Neovim config, which loads its VS Code profile.
    #
    # Windows' VS Code starts it through wsl.exe in local windows (`just
    # vscode-windows` writes those settings). vscode-neovim calls `wslpath`
    # from the WSL shell and from Neovim; NixOS-WSL links it only into /bin,
    # which NixOS keeps off PATH.
    (lib.mkIf (cfg.neovim.enable && isWsl) {
      home.packages = [
        (pkgs.runCommand "wslpath" { } ''
          mkdir -p $out/bin
          ln -s /init $out/bin/wslpath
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

            "vscode-neovim.neovimExecutablePaths.${platform}" = "nvim";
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
