# headless-mac home cap preset: agents, T3 Code, git, ssh, cluster access
# and the iOS release tools. Nothing macOS or Xcode already ships (python3,
# clang, lsof, file, dig and the like) and no language servers; anything
# else is a `,` (comma) away.
{ lib, ... }:
{
  dotfiles = {
    agents.enable = lib.mkDefault true;
    agenticTooling = {
      browser.enable = lib.mkDefault true;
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
    vcs.git.enable = lib.mkDefault true;
    vcs.gh.token.enable = lib.mkDefault true;
    shell = {
      zsh.devExtras = lib.mkDefault true;
      nushell.devExtras = lib.mkDefault true;
    };
    tooling = {
      kube.enable = lib.mkDefault true;
      appStoreConnect.enable = lib.mkDefault true;
      simslim.enable = lib.mkDefault true;
    };
  };
}
