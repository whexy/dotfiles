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
    agents.antigravity.enable = true;
    tunnels.hostName = "proxmox";
    t3code = {
      server = {
        enable = true;
        tailnet.enable = true;
        # proxmox has neither a tunnel nor a post-quantum key; both come
        # when it returns (AGENTS.md#public-tunnels).
        tunnel.enable = false;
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
