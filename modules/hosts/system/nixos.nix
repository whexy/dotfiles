{
  config,
  flake,
  lib,
  pkgs,
  perSystem,
  ...
}:
let
  cfg = config.dotfiles.system;

  upgrader = import ../../../packages/dotfiles-upgraded/args.nix {
    inherit lib;
    fleet = flake.lib;
    package = perSystem.self.dotfiles-upgraded;
    mode = "nixos";
    cfg = cfg.autoUpgrade;
    ageSecrets = config.age.secrets;
  };
in
{
  config = lib.mkMerge [
    # Inert without systemd-boot. Each listed generation keeps its kernel and
    # initrd on the ESP, so under auto-upgrades an uncapped menu fills a
    # 512 MiB ESP, after which switch-to-configuration fails and the host
    # stops converging.
    { boot.loader.systemd-boot.configurationLimit = lib.mkDefault 15; }

    # Auto-upgrade of this host from the upstream repo, via the dotfiles-upgraded
    # daemon (packages/dotfiles-upgraded).
    # It replaces the stock nixos-upgrade.timer rather than joining it: two
    # concurrent rebuilds would contend on the Nix store lock.
    (lib.mkIf cfg.autoUpgrade.enable {
      age.secrets = upgrader.secrets;

      systemd.services.dotfiles-upgraded = {
        description = "Auto-upgrade this host from ${flake.lib.upstreamRef}";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];

        # The daemon is usually what runs the switch that changes this unit, so
        # the switch reloads it, and the reload restarts the daemon once that
        # switch has finished (flake.lib.upgraderReload).
        reloadIfChanged = true;

        # Mirrors the path nixos-upgrade.service gets: nixos-rebuild shells out
        # to git for the flake fetch and to tar/xz/gzip for substituted paths.
        path = [
          pkgs.coreutils
          pkgs.gnutar
          pkgs.xz.bin
          pkgs.gzip
          pkgs.gitMinimal
          config.nix.package.out
          config.programs.ssh.package
          config.system.build.nixos-rebuild
        ];

        environment =
          config.nix.envVars
          // {
            inherit (config.environment.sessionVariables) NIX_PATH;
            HOME = "/root";

            # Caps only the rebuilds this daemon runs; a manual rebuild keeps
            # the system default. systemd turns the \n into a real newline.
            NIX_CONFIG = "max-jobs = ${toString cfg.autoUpgrade.maxJobs}\ncores = ${toString cfg.autoUpgrade.cores}";
          }
          // config.networking.proxy.envVars;

        serviceConfig = {
          ExecStart = lib.escapeShellArgs upgrader.argv;
          ExecReload = flake.lib.upgraderReload {
            systemd = config.systemd.package;
            inherit (pkgs) util-linux;
            inherit (cfg.autoUpgrade) stateDir;
            user = false;
          };
          Restart = "always";
          RestartSec = 30;
          StateDirectory = "dotfiles-upgraded";

          # As root, nixos-rebuild's Nix opens the store directly instead of
          # going through nix-daemon, so evaluation, substitution and every
          # build run in this unit's cgroup; only switch-to-configuration
          # leaves it. A rebuild the OOM killer takes is retried later.
          CPUWeight = 20;
          IOWeight = 20;
          OOMScoreAdjust = 500;
        };
      };
    })

    (lib.mkIf cfg.earlyoom.enable {
      services.earlyoom = {
        enable = true;
        freeMemThreshold = 5;
        extraArgs = [
          # Pick the victim by resident memory alone; oom_score would also
          # weigh the oom_score_adj that services set for themselves.
          "--sort-by-rss"
          # Matched against the kernel's process name (/proc/<pid>/comm).
          # The T3 Code server's is node-MainThread, which other Node
          # processes do not take; `systemd` is the user manager, since PID 1
          # is never killed. An avoided process counts 3 GiB less resident
          # memory, so it goes first only when it outgrows the rest by that.
          "--avoid"
          "^(node-MainThread|dockerd|sshd|systemd)$"
        ];
      };
    })

    # Without swap, memory pressure evicts page cache until the machine
    # thrashes; zram gives cold anonymous pages somewhere to go first.
    (lib.mkIf cfg.zramSwap.enable { zramSwap.enable = true; })

    (lib.mkIf cfg.docs.enable { documentation.dev.enable = true; })

    (lib.mkIf cfg.fwupd.enable { services.fwupd.enable = true; })

    (lib.mkIf cfg.hardwareWatchdog.enable {
      systemd.settings.Manager = {
        RuntimeWatchdogSec = "1min";
        RebootWatchdogSec = "10min";
      };
      # A panic, oops or lockup reboots within seconds rather than waiting
      # for the hardware watchdog to notice.
      boot.kernel.sysctl = {
        "kernel.panic" = 10;
        "kernel.panic_on_oops" = 1;
        "kernel.softlockup_panic" = 1;
        "kernel.hardlockup_panic" = 1;
      };
    })

    (lib.mkIf cfg.bootAssessment.enable {
      boot.loader.systemd-boot.bootCounting = {
        enable = true;
        tries = cfg.bootAssessment.tries;
      };

      # boot-complete.target, which marks the boot entry good, waits for the
      # host to be reachable: a generation that boots but cannot get back
      # online is never blessed, and the internet watchdog's reboots spend
      # its tries until systemd-boot falls back to the last good one.
      systemd.services.boot-health = {
        description = "Wait for internet${lib.optionalString config.services.tailscale.enable " and the tailnet"} before marking this boot good";
        requiredBy = [ "boot-complete.target" ];
        before = [ "boot-complete.target" ];
        # It judges the booted generation, so a switch must never stop it:
        # stopping it stops boot-complete.target and with it
        # systemd-bless-boot, which the switch then starts again, and
        # `systemd-bless-boot good` fails once the booted entry has left the
        # ESP, failing the switch.
        restartIfChanged = false;
        unitConfig.X-StopOnRemoval = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "infinity";
          ExecStart = lib.getExe (
            pkgs.writeShellApplication {
              name = "boot-health";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.iputils
                pkgs.jq
              ]
              ++ lib.optional config.services.tailscale.enable config.services.tailscale.package;
              text = ''
                targets=(${lib.escapeShellArgs config.dotfiles.network.internetWatchdog.targets})
                online() {
                  local target
                  for target in "''${targets[@]}"; do
                    if ping -n -q -c 1 -W 5 "$target" >/dev/null 2>&1; then
                      return 0
                    fi
                  done
                  return 1
                }
                tailnet() {
                  ${
                    if config.services.tailscale.enable then
                      ''
                        tailscale status --json 2>/dev/null |
                          jq -e '.BackendState == "Running" and .Self.Online == true' >/dev/null
                      ''
                    else
                      "true"
                  }
                }
                until online && tailnet; do
                  sleep 15
                done
                echo "online; this boot is good"
              '';
            }
          );
        };
      };
    })

    (lib.mkIf cfg.diskHealth.enable {
      services.smartd.enable = true;
      services.btrfs.autoScrub = {
        enable = lib.any (fs: fs.fsType == "btrfs") (lib.attrValues config.fileSystems);
        interval = "monthly";
      };
    })

    (lib.mkIf cfg.bootvine.enable {
      services.bootvine.enable = true;
      # bootvine silences the console only once it starts; this keeps the
      # kernel's earlier warnings off the screen (they stay in the journal).
      boot.consoleLogLevel = lib.mkDefault 3;
    })
  ];
}
