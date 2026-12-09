{ flake, hostName, ... }:
{
  imports = flake.lib.nixosHost {
    system = "x86_64-linux";
    inherit hostName;
    caps = [ "base" ];
  };

  # Tailscale peer relay in a Proxmox VM on b3srv0, the lab router, which
  # NATs its VMs behind 165.124.184.248 and forwards UDP 40000 here. The VMs
  # share that address, so this node's WireGuard port must differ from
  # mudd's (41641) and k8s-3's (41700) for the masquerade to preserve it.
  dotfiles = {
    system = {
      autoUpgrade.enable = true;
      zramSwap.enable = true;
    };
    platform.qemuGuest.enable = true;
    network.tailscale = {
      enable = true;
      ssh.enable = true;
      port = 41645;
      peerRelay = {
        port = 40000;
        staticEndpoints = [ "165.124.184.248:40000" ];
      };
    };
    # Reached from mudd over the lab LAN until it joins the tailnet.
    services.openssh = {
      enable = true;
      hardened = true;
    };
  };

  # Installed from `system.build.diskoImagesScript`, whose root cannot grow
  # after import, so the image is the VM's whole disk.
  disko.devices.disk.main.imageSize = "32G";

  system.stateVersion = "26.05";
}
