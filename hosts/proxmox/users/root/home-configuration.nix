{ inputs, ... }:
{
  imports = [
    inputs.self.homeModules.standalone
  ]
  ++ inputs.self.lib.homeCapsModules [
    "base"
    "sysadmin"
  ];

  dotfiles = {
    autoUpgrade.enable = true;
    # proxmox is on the tailnet, and root is trusted by its Nix daemon.
    nix.ciCache.enable = true;
    llmGateways.tailnet.enable = true;
    tunnels = {
      hostName = "proxmox";
      # No post-quantum key yet, so no tunnel token to run its tunnel with
      # (secrets/secrets.nix offline).
      enable = false;
    };
    t3code = {
      server = {
        enable = true;
        tailnet.enable = true;
      };
      pair.enable = true;
    };
    # The Macs reach root's personal Rex server over ssh, as the ssh
    # config's proxmox alias.
    terminal.rex.route = "ssh://proxmox";
  };

  home.homeDirectory = "/root";

  home.stateVersion = "26.05";
}
