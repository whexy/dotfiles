{ flake, hostName, ... }:
{
  imports = flake.lib.nixosHost {
    system = "x86_64-linux";
    inherit hostName;
    caps = [
      "base"
      "dev"
      "agent"
    ];
  };

  # Subnet router for the lab LAN, which ens18 sits on. `tailscale set` keeps
  # routes after the flag is dropped, so withdrawing them takes an explicit
  # empty `--advertise-routes=`.
  services.tailscale = {
    useRoutingFeatures = "server";
    extraSetFlags = [ "--advertise-routes=192.168.2.0/24" ];
  };

  dotfiles = {
    platform.qemuGuest.enable = true;
    memory.diskSwap.size = 16;
    # Leaves about 17 of mudd's 48 GiB to the agents, Nix and the system.
    virtualization.docker.memoryCap = "65%";
  };

  # journald drops container output when several containers log at full speed.
  virtualisation.docker = {
    logDriver = "local";
    daemon.settings.log-opts = {
      max-size = "20m";
      max-file = "5";
    };
  };

  system.stateVersion = "25.11";
}
