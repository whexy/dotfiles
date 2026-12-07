# Incus host for the clusters-work node k8s-7, a VM that leaves with this
# machine by 2027. The guest bridge, NAT-PMP responder and firewall follow
# venus and mars (clusters-work docs/networking.md, "Incus hosts"): the guest
# runs tailscaled on its own pinned port behind this host's masquerade and
# leases that port here, so peers without a port mapping of their own still
# reach it directly.
{ config, ... }:
let
  bridge = "incusbr0";
  subnet = "10.77.0.0/24";
  uplink = "enp0s31f6";
in
{
  virtualisation.incus.preseed = {
    networks = [
      {
        name = bridge;
        type = "bridge";
        config = {
          "ipv4.address" = "10.77.0.1/24";
          "ipv4.nat" = "true";
          "ipv6.address" = "none";
        };
      }
    ];
    storage_pools = [
      {
        name = "default";
        driver = "dir";
        config.source = "/var/lib/incus-pool";
      }
    ];
    profiles = [
      {
        name = "default";
        # A watchdog the guest's systemd pets: QEMU resets a frozen guest,
        # and Incus starts it again. Applies at the instance's next start.
        config."raw.qemu" = "-device i6300esb";
        devices = {
          eth0 = {
            name = "eth0";
            network = bridge;
            type = "nic";
          };
          root = {
            path = "/";
            pool = "default";
            type = "disk";
          };
        };
      }
    ];
  };

  # DHCP and DNS from the bridge's dnsmasq, and NAT-PMP from miniupnpd.
  networking.firewall.interfaces.${bridge} = {
    allowedUDPPorts = [
      53
      67
      5351
    ];
    allowedTCPPorts = [ 53 ];
  };

  services.miniupnpd = {
    enable = true;
    externalInterface = uplink;
    internalIPs = [ bridge ];
    natpmp = true;
    upnp = false;
    appendConfig = ''
      allow 1024-65535 ${subnet} 1024-65535
      deny 0-65535 0.0.0.0/0 0-65535
    '';
  };

  systemd = {
    # VM disks are raw image files, and the OSD disk takes random writes:
    # nodatacow (+C, inherited by new files) keeps btrfs from fragmenting them.
    # It also turns off compression and checksums for those files only.
    tmpfiles.rules = [
      "d /var/lib/incus-pool 0711 root root -"
      "h /var/lib/incus-pool - - - - +C"
    ];

    # boot.autostart acts only when incusd starts. An instance that stops on
    # its own (QEMU killed or crashed) would stay down with nobody here to
    # start it; to stop one on purpose, set its boot.autostart to false first.
    services.incus-keepalive = {
      description = "Start Incus instances that should be running";
      after = [ "incus.service" ];
      requires = [ "incus.service" ];
      path = [ config.virtualisation.incus.package.client ];
      script = ''
        incus list --format csv --columns ns | while IFS=, read -r name status; do
          if [ "$status" = STOPPED ] && [ "$(incus config get "$name" boot.autostart)" = true ]; then
            echo "starting $name"
            incus start "$name" || true
          fi
        done
      '';
      serviceConfig.Type = "oneshot";
    };
    timers.incus-keepalive = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "5min";
        OnUnitInactiveSec = "1min";
      };
    };

    # miniupnpd exits when its listening interface is missing, and incusd
    # creates the bridge only once it runs. k8s-7 autostarts, so incusd runs at
    # every boot anyway.
    services.miniupnpd = {
      wants = [ "incus-preseed.service" ];
      after = [ "incus-preseed.service" ];
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = "10s";
      };
    };
  };
}
