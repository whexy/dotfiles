# System group: timezone, auto-upgrade, boot menu size, boot console,
# memory pressure (earlyoom, zram swap), developer documentation, Xcode
# management.
{ config, lib, ... }:
let
  cfg = config.dotfiles.system;
in
{
  options.dotfiles.system = {
    timezone.enable = lib.mkEnableOption "the dotfiles timezone (America/Chicago)";

    autoUpgrade = import ../../../packages/dotfiles-upgraded/options.nix {
      inherit lib;
      subject = "host";

      configuration = lib.mkOption {
        type = lib.types.str;
        default = config.dotfiles.host.hostName;
        defaultText = "config.dotfiles.host.hostName";
        description = ''
          The nixosConfigurations.<name> (NixOS) or
          darwinConfigurations.<name> (Darwin) output of the upstream repo
          (flake.lib.upstreamRef) to switch to. Override when the flake
          output name differs from the runtime hostname.
        '';
        example = "remote-dev";
      };

      stateDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/dotfiles-upgraded";
        readOnly = true;
        description = ''
          Where the daemon keeps its state and publishes its health signal,
          status.json. Fixed because NixOS's StateDirectory= creates it.
        '';
      };
    };

    fwupd.enable = lib.mkEnableOption "Linux Vendor firmware service";

    hardwareWatchdog.enable = lib.mkEnableOption ''
      the hardware watchdog (NixOS only): systemd pets it, so the machine
      resets itself if the kernel or PID 1 freezes, and a reboot that hangs
      on the way down is forced after 10 minutes. The kernel also reboots
      on a panic, oops or lockup. For unattended machines with a watchdog
      device'';

    bootAssessment = {
      enable = lib.mkEnableOption ''
        systemd-boot boot counting (NixOS only): a new generation is marked
        good only once the host is back on the internet (and the tailnet,
        with Tailscale on), and one that fails `tries` boots in a row is
        skipped for the last good generation. Pair it with the internet
        watchdog, whose reboots spend the tries'';
      tries = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = "Boots a new generation gets to come online before it is considered bad.";
      };
    };

    diskHealth.enable = lib.mkEnableOption "SMART monitoring of every disk and a monthly scrub of btrfs filesystems (NixOS only)";

    bootvine.enable = lib.mkEnableOption "bootvine, a live tree of systemd jobs on the console during boot (from the initrd) and shutdown";

    earlyoom.enable = lib.mkEnableOption ''
      earlyoom, which kills the process with the largest resident memory
      before the kernel starts thrashing (NixOS)'';

    zramSwap.enable = lib.mkEnableOption "compressed swap in RAM (zram, NixOS)";

    docs.enable = lib.mkEnableOption "developer documentation (man pages for syscalls & libc, sections 2 and 3)";

    xcodes.enable = lib.mkEnableOption "the Xcodes app for installing and switching Xcode versions (macOS)";
  };

  config = lib.mkMerge [
    # Every secret is encrypted to post-quantum recipients only, so agenix's
    # default, the SSH host keys, has nothing to open.
    { age.identityPaths = [ config.age.key.path ]; }
    (lib.mkIf cfg.timezone.enable { time.timeZone = "America/Chicago"; })
  ];
}
