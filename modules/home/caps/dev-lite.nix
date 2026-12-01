# dev-lite home cap preset: terminal UX, git, ssh, AI agents, and essential
# CLI tools. Enables only the lightweight tooling bundles — language
# toolchains and other heavy bundles stay in the "dev" cap.
args@{ lib, ... }:
let
  osConfig = args.osConfig or null;
in
{
  dotfiles = {
    agents.enable = lib.mkDefault true;
    agenticTooling = {
      transcribe.enable = lib.mkDefault true;
      wechat.enable = lib.mkDefault true;
      webGuidance.enable = lib.mkDefault true;
    };
    t3code = {
      enable = lib.mkDefault true;
      pair.enable = lib.mkDefault true;
    };
    ssh.enable = lib.mkDefault true;
    nix.ghTokenFlakes.enable = lib.mkDefault true;
    vcs = {
      git.enable = lib.mkDefault true;
    };
    shell = {
      zsh.devExtras = lib.mkDefault true;
      # Integrated homes follow the system dev-lite cap.
      nushell.enable = lib.mkIf (osConfig == null) (lib.mkDefault true);
      nushell.devExtras = lib.mkDefault true;
    };
    # Daily scripting maintenance: Nix, config files, Markdown, Typst,
    # shell, and Python.
    editor = {
      neovim.dev = lib.mkDefault true;
      config.enable = lib.mkDefault true;
      markdown.enable = lib.mkDefault true;
      nix.enable = lib.mkDefault true;
      python.enable = lib.mkDefault true;
      shell.enable = lib.mkDefault true;
      typst.enable = lib.mkDefault true;
    };

    tooling = {
      cli.enable = lib.mkDefault true;
      network.enable = lib.mkDefault true;
      kube.enable = lib.mkDefault true;
      appStoreConnect.enable = lib.mkDefault true;
      aws.enable = lib.mkDefault true;
      cloudflare = {
        cli.enable = lib.mkDefault true;
        apiToken.enable = lib.mkDefault true;
      };
      celld.enable = lib.mkDefault true;
      wdl.enable = lib.mkDefault true;
      clustersWorkKey.enable = lib.mkDefault true;
    };
  };

  services.gpg-agent = {
    enable = lib.mkDefault true;
  };

  programs.nix-index-database.comma.enable = lib.mkDefault true;
}
