# Network group: firewall backend, NetworkManager, Tailscale.
{ lib, ... }:
{
  options.dotfiles.network = {
    firewall.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the NixOS firewall.";
    };
    nftables.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use nftables as the firewall backend (required by Incus).";
    };
    networkmanager.enable = lib.mkEnableOption "NetworkManager";
    internetWatchdog = {
      enable = lib.mkEnableOption ''
        rebooting the host after it has had no internet for `timeout` (NixOS
        only), for unattended machines whose network stack can wedge
      '';
      timeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 20;
        description = ''
          Minutes without a successful probe before rebooting. The count
          starts when the watchdog starts, so each boot gets the full grace
          period and a lasting outage reboots at most once per `timeout`.
        '';
      };
      targets = lib.mkOption {
        type = lib.types.nonEmptyListOf lib.types.str;
        default = [
          "1.1.1.1"
          "8.8.8.8"
          "9.9.9.9"
        ];
        description = ''
          Addresses pinged each minute; any one answering counts as online.
          IP literals, so a broken resolver alone does not trigger a reboot.
        '';
      };
      maxTimeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 240;
        description = ''
          Longest wait, in minutes, before rebooting. From the second reboot
          in a row that never got back online, each wait doubles up to this,
          so a lasting upstream outage is retried less and less often but
          never given up on.
        '';
      };
      linkReset = {
        enable = lib.mkEnableOption ''
          resetting `interface` while the host is offline, well before the
          reboot: bounce the link, then rebind its driver, then remove and
          rescan its PCI device, repeating while offline. It runs as its own
          service, so a reset that hangs in the driver cannot hold off the
          reboot
        '';
        interface = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "enp0s31f6";
          description = ''
            Kernel name of the uplink to reset. A rebind or rescan re-adds the
            device, so it must get this name back (a .link file matching its
            PCI path) along with any MAC address the network expects.
          '';
        };
        after = lib.mkOption {
          type = lib.types.ints.positive;
          default = 2;
          description = ''
            Minutes without a successful probe before the first reset. Later
            steps follow 90 seconds apart, and the sequence restarts every
            5 minutes while the host stays offline.
          '';
        };
      };
    };
    tailscale = {
      enable = lib.mkEnableOption ''
        Tailscale on this host. On WSL the Windows client owns the node, so
        only a CLI that drives it is installed
      '';
      watchdog = {
        enable = lib.mkEnableOption ''
          restarting tailscaled, and then rebooting, while the internet answers
          but the tailnet does not (NixOS): this node is offline to the
          control plane and no listed peer answers a `tailscale ping`
        '';
        peers = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "vps-01" ];
          description = "Tailnet peers whose answer to `tailscale ping` counts as the tailnet working.";
        };
        restartAfter = lib.mkOption {
          type = lib.types.ints.positive;
          default = 5;
          description = "Minutes of tailnet outage, with internet up, before each restart of tailscaled.";
        };
        rebootAfter = lib.mkOption {
          type = lib.types.ints.positive;
          default = 30;
          description = "Minutes of tailnet outage, with internet up, before rebooting.";
        };
      };
      userOperator = lib.mkEnableOption ''
        the primary user as Tailscale operator, so user services can change
        tailscaled state (e.g. `tailscale serve`) without root
      '';
      ssh.enable = lib.mkEnableOption ''
        Tailscale SSH: tailscaled answers port 22 on this host's tailnet
        addresses and admits only connections the tailnet policy's `ssh`
        rules allow, so OpenSSH is no longer reachable over the tailnet. Off
        turns a previously enabled server off (not on WSL, where the Windows
        client cannot run one)
      '';
      port = lib.mkOption {
        type = lib.types.port;
        default = 41641;
        description = ''
          UDP port tailscaled binds for WireGuard (Linux only; tailscaled on
          macOS is launchd-managed and takes no port).

          Direct connections need the outbound NAT to preserve this exact port.
          Linux masquerade does so only while no other tailscaled behind the same
          external IP wants the same one; on a collision it allocates a fresh port
          per flow, the STUN-discovered endpoint goes stale, and remote peers fall
          back to DERP. Hosts that share an external IP with other Tailscale nodes
          (Incus guests on one host) must give each node a distinct value.
        '';
      };
      peerRelay = {
        port = lib.mkOption {
          type = lib.types.nullOr lib.types.port;
          default = null;
          example = 40000;
          description = ''
            UDP port on which this host serves as a Tailscale peer relay
            (NixOS), or null for none. The firewall opens it, and any NAT in
            front of the host must forward it from the internet. Peers relay
            through it only where the tailnet policy grants them
            `tailscale.com/cap/relay` to this node.
          '';
        };
        staticEndpoints = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "192.0.2.1:40000" ];
          description = ''
            `IP:port` endpoints the relay advertises besides the addresses it
            discovers itself: the public address and forwarded port of a NAT
            in front of the host.
          '';
        };
      };
      rex = {
        enable = lib.mkEnableOption ''
          Rex for the primary user on the tailnet, at
          `https://<MagicDNS name>:<port>`. On macOS, Tailscale Serve forwards
          to the Rex app's server, which cannot tell callers apart, so every
          tailnet device the ACL lets reach this host gets a shell as that
          user. On NixOS, Rex's login server serves the route and admits only
          the tailnet owner's login, as that user. On WSL, the Windows node
          serves it from the user's personal server, which cannot tell callers
          apart either
        '';
        port = lib.mkOption {
          type = lib.types.port;
          default = 7297;
          description = ''
            HTTPS port of the Rex route. Rex clients try HTTPS on 7297 for a
            bare host name, so with this port a client adds the host by its
            MagicDNS name alone.
          '';
        };
      };
    };
    wslServe = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            port = lib.mkOption {
              type = lib.types.port;
              description = "Port on the Windows node's tailnet addresses.";
            };
            https = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Whether Serve ends TLS with the node's certificate and proxies
                HTTP, rather than forwarding raw TCP.
              '';
            };
            target = lib.mkOption {
              type = lib.types.str;
              example = "127.0.0.1:22";
              description = "Loopback `host:port` of the WSL service.";
            };
          };
        }
      );
      default = { };
      description = ''
        Services the Windows Tailscale node serves from WSL (WSL only).
        Windows' loopback reaches WSL's listening ports, so Tailscale Serve
        there forwards to them. Turning a route off leaves it on the node;
        remove it with `tailscale serve`.
      '';
    };
    macAddresses = lib.mkOption {
      type = lib.types.attrsOf (lib.types.strMatching "([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}");
      default = { };
      example = {
        en0 = "90:09:d0:27:f6:fa";
      };
      description = ''
        MAC addresses assigned to interfaces at boot, for networks that lease
        only to a registered address (macOS only).
      '';
    };
    tailscaleOnly.interfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "en0"
        "en1"
      ];
      description = ''
        Interfaces that drop inbound traffic unless it answers a connection
        this host opened, so services are reachable only over Tailscale (macOS
        only; NixOS hosts use the firewall). DHCP and IPv6 neighbor discovery
        still pass.
      '';
    };
  };
}
