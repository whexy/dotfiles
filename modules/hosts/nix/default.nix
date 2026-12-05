# Nix group: package manager settings (caches, garbage collection,
# optimisation, builder VM).
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.dotfiles.nix;

  # Darwin hosts build against the nixpkgs-darwin branch, so their registry
  # entry has to follow the same input the host's pkgs came from.
  systemNixpkgs = if pkgs.stdenv.hostPlatform.isDarwin then inputs.nixpkgs-darwin else inputs.nixpkgs;
in
{
  options.dotfiles.nix = {
    caches.enable = lib.mkEnableOption "dotfiles binary caches and flake settings";
    ciCache.enable = lib.mkOption {
      type = lib.types.bool;
      default = config.dotfiles.network.tailscale.enable;
      defaultText = lib.literalExpression "config.dotfiles.network.tailscale.enable";
      example = false;
      description = ''
        Whether the Nix daemon substitutes, for every user, from whexy/ci-cache's
        cache of CI builds. It follows Tailscale because the cache is served
        only on the tailnet.
      '';
    };
    pinRegistry.enable = lib.mkEnableOption "pinning the `nixpkgs` flake reference to this system's nixpkgs";
    gc.enable =
      lib.mkEnableOption "daily generation retention (5 recent, 4 weekly, 3 monthly) and garbage collection"
      // {
        default = config.dotfiles.system.autoUpgrade.enable;
        defaultText = lib.literalExpression "config.dotfiles.system.autoUpgrade.enable";
      };
    optimise.enable = lib.mkEnableOption "automatic nix store optimisation";
    fseventsIgnore.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      example = false;
      description = ''
        Whether macOS's fseventsd ignores the Nix volume, through the
        undocumented `/nix/.fseventsd/ignore` marker. Finder relists all of
        `/nix/store` on every store change once a window has shown a symlink
        into it, and keeps doing so after the window closes; without events
        it has nothing to react to. Nothing that relies on FSEvents sees
        changes under `/nix`; kqueue watchers still do. fseventsd reads the
        marker when it mounts the volume, so a change takes effect after the
        next reboot. No effect on NixOS.
      '';
    };
    linuxBuilder.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      example = true;
      description = ''
        Whether to enable the nix-darwin Linux builder VM (build NixOS
        configurations on macOS). It does not start at boot; start and stop
        it with:

            sudo launchctl kickstart system/org.nixos.linux-builder
            sudo launchctl kill SIGTERM system/org.nixos.linux-builder

        While it is stopped or still booting, Nix cannot reach it and fails
        any Linux derivation that no binary cache provides.
      '';
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = config.dotfiles.system.autoUpgrade.enable -> cfg.gc.enable;
          message = "Auto-updating systems must enable dotfiles.nix.gc.enable.";
        }
      ];
    }
    (lib.mkIf cfg.caches.enable {
      # nixpkgs.config.allowUnfree is set at the blueprint level in flake.nix;
      # setting it here would trip the "nixpkgs.config with nixpkgs.pkgs" assertion
      # since blueprint injects nixpkgs.pkgs into every host.
      nix.settings = import ../../../lib/nix-settings.nix;
    })

    (lib.mkIf cfg.ciCache.enable {
      nix.settings = import ../../../lib/ci-cache-settings.nix;
    })

    (lib.mkIf cfg.pinRegistry.enable {
      nix = {
        # `nix run nixpkgs#pkg` would otherwise re-resolve a branch head on
        # every call under tarball-ttl = 0. Pinning also makes ad-hoc commands
        # use the same package set as the system closure, unfree included.
        registry.nixpkgs.to = {
          type = "path";
          path = "${pkgs.callPackage ../../../lib/unfree-nixpkgs.nix { nixpkgs = systemNixpkgs; }}";
        };

        # Deliberately unpinned: `nix shell unstable#pkg` reaches packages
        # newer than the stable system branch.
        registry.unstable.to = {
          type = "github";
          owner = "NixOS";
          repo = "nixpkgs";
          ref = "nixpkgs-unstable";
        };

        # Takes precedence over the channel entry so `<nixpkgs>` agrees with
        # the registry.
        nixPath = lib.mkBefore [ "nixpkgs=${systemNixpkgs}" ];
      };
    })

    (lib.mkIf cfg.gc.enable {
      nix.gc = {
        automatic = true;
      };
    })

    (lib.mkIf cfg.optimise.enable {
      nix = {
        optimise.automatic = true;
        settings.auto-optimise-store = true;
      };
    })
  ];
}
