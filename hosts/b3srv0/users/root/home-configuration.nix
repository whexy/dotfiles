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
    tunnels.hostName = "b3srv0";
    # Off the tailnet, so the tunnel is the server's public route.
    t3code = {
      server.enable = true;
      pair.enable = true;
    };
    # Runs no Tailscale daemon; the relay publishes the T3 server on the
    # tailnet, and its agents and upgrader reach tailnet origins through it.
    tailnetRelay = {
      enable = true;
      hostName = "b3srv0-relay";
    };
  };

  home.homeDirectory = "/root";

  home.stateVersion = "26.05";
}
