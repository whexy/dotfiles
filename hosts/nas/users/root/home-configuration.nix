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
    tailnet.enable = true;
    ssh.enable = true;
    # Root is trusted by its Nix daemon.
    nix.ciCache.enable = true;
    tunnels.hostName = "nas";
    # The Macs reach root's personal Rex server over ssh, as the ssh
    # config's nas alias.
    terminal.rex.route = "ssh://nas";
    # Rex for iOS cannot use that alias.
    terminal.rex.server.tailscaleServe.enable = true;
  };

  home.homeDirectory = "/root";

  home.stateVersion = "26.05";
}
