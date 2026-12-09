{
  config,
  inputs,
  lib,
  perSystem,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.network;
  # WSL shares the Windows network stack, so the Windows client owns the
  # tailnet node; a Linux tailscaled there would register a second one.
  inherit (config.dotfiles.host) wsl;
in
{
  imports = [ inputs.rex.nixosModules.default ];

  config = lib.mkMerge [
    {
      networking = {
        firewall.enable = cfg.firewall.enable;
        nftables.enable = cfg.nftables.enable;
      };
    }

    (lib.mkIf cfg.networkmanager.enable { networking.networkmanager.enable = true; })

    (lib.mkIf cfg.internetWatchdog.enable {
      systemd.services.internet-watchdog = {
        description = "Reboot after ${toString cfg.internetWatchdog.timeout} minutes without internet";
        wantedBy = [ "multi-user.target" ];
        # Restarting on switch would reset the outage clock.
        restartIfChanged = false;
        serviceConfig = {
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "internet-watchdog";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.iputils
                pkgs.systemd
              ];
              text = ''
                targets=(${lib.escapeShellArgs cfg.internetWatchdog.targets})
                base=${toString (cfg.internetWatchdog.timeout * 60)}
                max=${toString (cfg.internetWatchdog.maxTimeout * 60)}

                # Reboots in a row that never got back online. Each one doubles
                # the wait from the second on, so a lasting upstream outage
                # does not reboot the host every `timeout` for days.
                state=$STATE_DIRECTORY/offline-reboots
                reboots=$(cat "$state" 2>/dev/null || echo 0)
                [[ $reboots =~ ^[0-9]+$ ]] || reboots=0
                limit=$base
                for (( i = 1; i < reboots && limit < max; i++ )); do
                  limit=$(( limit * 2 ))
                done
                if (( limit > max )); then
                  limit=$max
                fi
                echo "started after $reboots offline reboot(s); rebooting after $(( limit / 60 )) minutes offline"

                last_ok=$SECONDS
                while true; do
                  for target in "''${targets[@]}"; do
                    if ping -n -q -c 1 -W 5 "$target" >/dev/null 2>&1; then
                      if (( SECONDS - last_ok > 120 )); then
                        echo "internet back after $(( (SECONDS - last_ok) / 60 )) minutes"
                      fi
                      if (( reboots > 0 )); then
                        echo 0 >"$state"
                        reboots=0
                        limit=$base
                      fi
                      last_ok=$SECONDS
                      break
                    fi
                  done
                  down=$(( SECONDS - last_ok ))
                  if (( down >= limit )); then
                    echo "no internet for $(( down / 60 )) minutes; rebooting"
                    echo $(( reboots + 1 )) >"$state"
                    sync "$state"
                    systemctl reboot --check-inhibitors=no
                    exit 0
                  elif (( down >= 120 )); then
                    echo "no internet for $(( down / 60 )) minutes"
                  fi
                  sleep 60
                done
              '';
            }
          );
          StateDirectory = "internet-watchdog";
          Restart = "always";
          RestartSec = 10;
        };
      };
    })

    (lib.mkIf cfg.internetWatchdog.linkReset.enable {
      assertions = [
        {
          assertion = cfg.internetWatchdog.linkReset.interface != null;
          message = "dotfiles.network.internetWatchdog.linkReset.interface must name the uplink to reset.";
        }
      ];

      systemd.services.internet-link-reset = {
        description = "Reset ${toString cfg.internetWatchdog.linkReset.interface} while there is no internet";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "internet-link-reset";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.iproute2
                pkgs.iputils
              ];
              text = ''
                iface=${lib.escapeShellArg cfg.internetWatchdog.linkReset.interface}
                targets=(${lib.escapeShellArgs cfg.internetWatchdog.targets})
                first=${toString (cfg.internetWatchdog.linkReset.after * 60)}
                gap=90
                pause=300

                # Resolved while the interface exists: after an unbind or a PCI
                # remove it is gone until the device is re-added.
                dev=""
                driver=""
                resolve() {
                  if [[ -e /sys/class/net/$iface/device/driver ]]; then
                    dev=$(readlink -f "/sys/class/net/$iface/device")
                    driver=$(basename "$(readlink -f "$dev/driver")")
                  fi
                }

                online() {
                  local target
                  for target in "''${targets[@]}"; do
                    if ping -n -q -c 1 -W 5 "$target" >/dev/null 2>&1; then
                      return 0
                    fi
                  done
                  return 1
                }

                reset_step() {
                  local pci
                  pci=$(basename "$dev")
                  case $1 in
                    0)
                      echo "bouncing $iface"
                      ip link set dev "$iface" down || true
                      sleep 2
                      ip link set dev "$iface" up || true
                      ;;
                    1)
                      echo "rebinding $pci to $driver"
                      echo "$pci" >"/sys/bus/pci/drivers/$driver/unbind" || true
                      sleep 2
                      echo "$pci" >"/sys/bus/pci/drivers/$driver/bind" || true
                      ;;
                    2)
                      echo "removing and rescanning $pci"
                      echo 1 >"$dev/remove" || true
                      sleep 2
                      echo 1 >/sys/bus/pci/rescan || true
                      ;;
                  esac
                }

                last_ok=$SECONDS
                step=0
                next=$first
                while true; do
                  resolve
                  if online; then
                    if (( step > 0 )); then
                      echo "online again after $step reset step(s)"
                    fi
                    last_ok=$SECONDS
                    step=0
                    next=$first
                  else
                    down=$(( SECONDS - last_ok ))
                    if (( down >= next )); then
                      if [[ -n $dev ]]; then
                        reset_step $(( step % 3 ))
                      else
                        echo "$iface has never been seen; nothing to reset"
                      fi
                      step=$(( step + 1 ))
                      if (( step % 3 == 0 )); then
                        next=$(( down + pause ))
                      else
                        next=$(( down + gap ))
                      fi
                    fi
                  fi
                  sleep 20
                done
              '';
            }
          );
          Restart = "always";
          RestartSec = 10;
          # A driver call stuck on wedged hardware cannot be killed; do not
          # let it hold up the watchdog's reboot.
          TimeoutStopSec = 10;
        };
      };
    })

    (lib.mkIf (cfg.tailscale.enable && !wsl) {
      services.tailscale = {
        enable = true;
        package = perSystem.self.tailscale;
        port = cfg.tailscale.port;
        # trustedInterfaces below covers traffic inside the tunnel, not the UDP
        # underlay tailscaled binds. Without this the nixos-fw input chain drops
        # unsolicited packets on that port, so a peer whose source port this
        # host cannot predict -- a Kubernetes pod behind flannel's `MASQUERADE
        # --random-fully` -- never establishes a direct path and stays on DERP.
        # Ordinary peers hide the problem because this host dials them first and
        # conntrack admits the reply.
        openFirewall = true;
      };
      networking.firewall.trustedInterfaces = [ "tailscale0" ];
    })

    (lib.mkIf (cfg.tailscale.enable && cfg.tailscale.watchdog.enable && !wsl) {
      systemd.services.tailscale-watchdog = {
        description = "Restart tailscaled, then reboot, while the internet works but the tailnet does not";
        wantedBy = [ "multi-user.target" ];
        after = [ "tailscaled.service" ];
        serviceConfig = {
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "tailscale-watchdog";
              runtimeInputs = [
                config.services.tailscale.package
                pkgs.coreutils
                pkgs.iputils
                pkgs.jq
                pkgs.systemd
              ];
              text = ''
                targets=(${lib.escapeShellArgs cfg.internetWatchdog.targets})
                peers=(${lib.escapeShellArgs cfg.tailscale.watchdog.peers})
                restart_after=${toString (cfg.tailscale.watchdog.restartAfter * 60)}
                reboot_after=${toString (cfg.tailscale.watchdog.rebootAfter * 60)}

                online() {
                  local target
                  for target in "''${targets[@]}"; do
                    if ping -n -q -c 1 -W 5 "$target" >/dev/null 2>&1; then
                      return 0
                    fi
                  done
                  return 1
                }

                # Healthy while the control plane sees this node or any peer
                # answers, so neither a coordination-server outage nor the
                # peers being down alone counts against it.
                tailnet() {
                  local peer
                  if tailscale status --json 2>/dev/null |
                    jq -e '.BackendState == "Running" and .Self.Online == true' >/dev/null; then
                    return 0
                  fi
                  for peer in "''${peers[@]}"; do
                    if tailscale ping -c 1 --timeout 5s "$peer" >/dev/null 2>&1; then
                      return 0
                    fi
                  done
                  return 1
                }

                last_ok=$SECONDS
                restarted=0
                while true; do
                  # Without internet the tailnet cannot work; that outage is
                  # the internet watchdog's.
                  if ! online || tailnet; then
                    if (( SECONDS - last_ok > 120 )); then
                      echo "tailnet back after $(( (SECONDS - last_ok) / 60 )) minutes"
                    fi
                    last_ok=$SECONDS
                    restarted=0
                  else
                    down=$(( SECONDS - last_ok ))
                    if (( down >= reboot_after )); then
                      echo "tailnet down for $(( down / 60 )) minutes with internet up; rebooting"
                      systemctl reboot --check-inhibitors=no
                      exit 0
                    elif (( down >= restart_after && SECONDS - restarted >= restart_after )); then
                      echo "tailnet down for $(( down / 60 )) minutes with internet up; restarting tailscaled"
                      systemctl restart tailscaled.service || true
                      restarted=$SECONDS
                    fi
                  fi
                  sleep 60
                done
              '';
            }
          );
          Restart = "always";
          RestartSec = 10;
        };
      };
    })

    # Set either way, so turning an option off stops a server tailscaled
    # would otherwise keep across restarts.
    (lib.mkIf (cfg.tailscale.enable && !wsl) {
      services.tailscale = {
        relayServerPort = if cfg.tailscale.peerRelay.port == null then "" else cfg.tailscale.peerRelay.port;
        extraSetFlags = [
          "--ssh=${lib.boolToString cfg.tailscale.ssh.enable}"
          "--relay-server-static-endpoints=${lib.concatStringsSep "," cfg.tailscale.peerRelay.staticEndpoints}"
        ];
      };
      # A switch restarts a changed unit only while it is active, and this
      # oneshot otherwise exits, so new flags would wait for tailscaled's
      # next start.
      systemd.services.tailscaled-set.serviceConfig.RemainAfterExit = true;
    })

    (lib.mkIf (cfg.tailscale.enable && cfg.tailscale.userOperator && !wsl) {
      services.tailscale.extraSetFlags = [ "--operator=${config.dotfiles.host.username}" ];
    })

    (lib.mkIf (cfg.tailscale.enable && wsl) {
      environment.systemPackages = [ pkgs.tailscale-wsl ];

      dotfiles.network.wslServe = {
        ssh = lib.mkIf config.services.openssh.enable {
          port = 22;
          target = "127.0.0.1:${toString (lib.head config.services.openssh.ports)}";
        };
        # The primary user's personal server listens here
        # (modules/home/terminal/rex.nix).
        rex = lib.mkIf cfg.tailscale.rex.enable {
          inherit (cfg.tailscale.rex) port;
          https = true;
          target = "127.0.0.1:${toString cfg.tailscale.rex.port}";
        };
      };
    })

    # A user service, because only the user's manager has WSL's interop, which
    # runs tailscale.exe. The routes are left in place on stop: removing port
    # 22's would cut the ssh session that switched this host.
    (lib.mkIf (cfg.tailscale.enable && wsl && cfg.wslServe != { }) {
      systemd.user.services.tailscale-wsl-serve = {
        description = "Tailscale Serve routes from the Windows node to WSL";
        wantedBy = [ "default.target" ];
        unitConfig.ConditionUser = config.dotfiles.host.username;
        path = [
          pkgs.tailscale-wsl
          pkgs.jq
          pkgs.coreutils
        ];
        serviceConfig = {
          ExecStart = pkgs.writeShellScript "tailscale-wsl-serve" ''
            while true; do
              if status=$(timeout -k 2 10 tailscale status --json) &&
                name=$(jq -er 'select(.BackendState == "Running") | .Self.DNSName | select(type == "string" and length > 0) | rtrimstr(".")' <<<"$status") &&
                serve=$(timeout -k 2 10 tailscale serve status --json); then
                ${lib.concatMapStrings (
                  route:
                  let
                    port = toString route.port;
                  in
                  if route.https then
                    ''
                      jq -e --arg host "$name:${port}" '.Web[$host].Handlers["/"].Proxy == "http://${route.target}"' <<<"$serve" >/dev/null ||
                        timeout -k 2 10 tailscale serve --bg --https=${port} http://${route.target} >/dev/null ||
                        echo 'tailscale-wsl-serve: could not route port ${port}; retrying' >&2
                    ''
                  else
                    ''
                      jq -e '.TCP["${port}"].TCPForward == "${route.target}"' <<<"$serve" >/dev/null ||
                        timeout -k 2 10 tailscale serve --bg --tcp=${port} tcp://${route.target} >/dev/null ||
                        echo 'tailscale-wsl-serve: could not route port ${port}; retrying' >&2
                    ''
                ) (lib.attrValues cfg.wslServe)}
              fi
              sleep 30
            done
          '';
          Restart = "always";
          RestartSec = 10;
        };
      };
    })

    # The login server learns each caller's Tailscale login from tailscaled,
    # which the Windows client on WSL cannot provide.
    (lib.mkIf (cfg.tailscale.enable && cfg.tailscale.rex.enable && !wsl) {
      services.rex.loginServer = {
        enable = true;
        accounts.${config.dotfiles.host.username}.principals = [ "tailscale:whexy@github" ];
        tailscaleServe = {
          enable = true;
          httpsPort = cfg.tailscale.rex.port;
        };
      };
    })
  ];
}
