{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.nix;
  cleanup = pkgs.callPackage ../../../packages/nix-cleanup { nixPackage = config.nix.package; };
in
{
  config = lib.mkMerge [
    # fseventsd checks `no_log` before `ignore`, and `no_log` still delivers
    # live events, so it has to go for `ignore` to apply.
    {
      system.activationScripts.postActivation.text =
        if cfg.fseventsIgnore.enable then
          ''
            if [ ! -e /nix/.fseventsd/ignore ] || [ -e /nix/.fseventsd/no_log ]; then
              mkdir -p /nix/.fseventsd
              rm -f /nix/.fseventsd/no_log
              touch /nix/.fseventsd/ignore
              echo 'fseventsd ignores /nix from the next reboot' >&2
            fi
          ''
        else
          ''
            if [ -e /nix/.fseventsd/ignore ]; then
              rm -f /nix/.fseventsd/ignore
              echo 'fseventsd watches /nix again from the next reboot' >&2
            fi
          '';
    }

    # Enable Linux builder VM for building NixOS configurations on macOS
    (lib.mkIf cfg.linuxBuilder.enable {
      nix.linux-builder = {
        enable = true;

        # VM resource allocation (4 cores, 6 GB RAM, 50 GB disk)
        config = {
          virtualisation = {
            cores = lib.mkForce 4;
            memorySize = lib.mkForce (6 * 1024); # 6 GB in MB
            diskSize = lib.mkForce (50 * 1024); # 50 GB in MB
          };
        };

        # Keep Nix store persistent for faster builds
        ephemeral = false;

        # Build machine settings
        maxJobs = 4;
        speedFactor = 1;
        supportedFeatures = [
          "kvm"
          "benchmark"
          "big-parallel"
        ];

        # Native Apple Silicon support only (fastest)
        systems = [ "aarch64-linux" ];
      };

      # The VM holds its cores and memory for as long as it runs, so it starts
      # on demand (see the option description) rather than at boot.
      launchd.daemons.linux-builder.serviceConfig = {
        KeepAlive = lib.mkForce false;
        RunAtLoad = lib.mkForce false;
      };
    })

    # launchd has no randomized delay, so the job draws the same 2h window
    # NixOS gets from its timer.
    (lib.mkIf cfg.gc.enable {
      nix.gc.interval = [
        {
          Hour = 3;
          Minute = 15;
        }
      ];
      launchd.daemons.nix-gc.command = lib.mkForce "${pkgs.writeShellScript "nix-gc" ''
        sleep $((RANDOM % 7200))
        exec ${lib.getExe cleanup} --system
      ''}";
    })
  ];
}
