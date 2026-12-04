{ inputs, ... }:
{
  imports = [
    inputs.self.homeModules.standalone
  ]
  ++ inputs.self.lib.homeCapsModules [
    "base"
    "dev"
  ];

  dotfiles = {
    autoUpgrade.enable = true;
    # Other admins have root on this shared server, so it decrypts none of the
    # dev cap's account credentials (secrets/secrets.nix's devUsers) and no
    # cluster's kubeconfig.
    tooling = {
      appStoreConnect.enable = false;
      aws.enable = false;
      cloudflare.apiToken.enable = false;
      clustersWorkKey.enable = false;
      kube.enable = false;
      woodpecker.enable = false;
    };
    # A100s, which have no video encoder.
    hardware.gpu = {
      vendor = "nvidia";
      videoEncoder = false;
    };
    tunnels.hostName = "mars";
    # Off the tailnet, so the tunnel is the server's only route.
    t3code.server.enable = true;
    # A shared server, kept off the tailnet; its agents reach the tailnet
    # gateways through this user's own relay, and ssh reaches it through the
    # relay too.
    tailnetRelay = {
      enable = true;
      hostName = "mars-relay";
      serves.ssh = {
        port = 22;
        target = "127.0.0.1:22";
      };
    };
    terminal.rex.server = {
      enable = true;
      hostName = "mars-rex";
    };
  };

  home.homeDirectory = "/data/wenxuan";

  home.stateVersion = "26.05";
}
