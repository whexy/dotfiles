# dev home cap preset: full development environment; terminal UX, git, ssh,
# AI agents, every language toolchain and the heavy tooling bundles.
# Package bundles live in the `tooling` and `editor` feature groups; this
# preset enables all of them. Hosts disable bundles with plain assignments.
args@{
  config,
  lib,
  pkgs,
  ...
}:
let
  osConfig = args.osConfig or null;
in
{
  dotfiles = {
    agents.enable = lib.mkDefault true;
    agenticTooling = {
      browser.enable = lib.mkDefault true;
      transcribe.enable = lib.mkDefault true;
      wechat.enable = lib.mkDefault true;
      webGuidance.enable = lib.mkDefault true;
      video.making.enable = lib.mkDefault (config.dotfiles.hardware.gpu.vendor != null);
      formalVerification.enable = lib.mkDefault true;
    };
    t3code = {
      enable = lib.mkDefault true;
      pair.enable = lib.mkDefault true;
    };
    ssh.enable = lib.mkDefault true;
    nix.ghTokenFlakes.enable = lib.mkDefault true;
    vcs.git.enable = lib.mkDefault true;
    vcs.gh.token.enable = lib.mkDefault true;
    shell = {
      zsh.devExtras = lib.mkDefault true;
      # Integrated homes follow the system dev cap.
      nushell.enable = lib.mkIf (osConfig == null) (lib.mkDefault true);
      nushell.devExtras = lib.mkDefault true;
      userBinPath.enable = lib.mkIf (osConfig == null) (lib.mkDefault true);
    };
    terminal.adopt.enable = lib.mkDefault true;
    editor = {
      neovim.dev = lib.mkDefault true;
      c.enable = lib.mkDefault true;
      config.enable = lib.mkDefault true;
      go.enable = lib.mkDefault true;
      javascript.enable = lib.mkDefault true;
      lua.enable = lib.mkDefault true;
      markdown.enable = lib.mkDefault true;
      nix.enable = lib.mkDefault true;
      python.enable = lib.mkDefault true;
      rust.enable = lib.mkDefault true;
      shell.enable = lib.mkDefault true;
      typst.enable = lib.mkDefault true;
      zig.enable = lib.mkDefault true;
    };

    tooling = {
      cli.enable = lib.mkDefault true;
      network.enable = lib.mkDefault true;
      kube.enable = lib.mkDefault true;
      extras.enable = lib.mkDefault true;
      debug.enable = lib.mkDefault true;
      woodpecker.enable = lib.mkDefault true;
      appStoreConnect.enable = lib.mkDefault true;
      simslim.enable = lib.mkDefault pkgs.stdenv.hostPlatform.isDarwin;
      aws.enable = lib.mkDefault true;
      cloudflare = {
        cli.enable = lib.mkDefault true;
        apiToken.enable = lib.mkDefault true;
      };
      celld.enable = lib.mkDefault true;
      # Sandboxes are reached only through the kubeconfig.
      craft.enable = lib.mkDefault config.dotfiles.tooling.kube.enable;
      clustersWorkKey.enable = lib.mkDefault true;
    };
  };
}
