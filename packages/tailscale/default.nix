# Tailscale ahead of nixpkgs, for the hybrid ML-KEM-768 WireGuard handshake
# that 1.106.3 added: peers negotiate it only when both run 1.106 or later.
# Drop this package, and its use in modules/hosts/network, once the nixpkgs
# release branch carries 1.106 or later.
{ pkgs, flake }:
pkgs.tailscale.overrideAttrs (
  finalAttrs: old: {
    version = "1.106.4";
    src = pkgs.fetchFromGitHub {
      owner = "tailscale";
      repo = "tailscale";
      tag = "v${finalAttrs.version}";
      hash = "sha256-Mgi9NeM+U/Abkz1HCHg0vTrEOS4FJpASmJBGIvIVnPE=";
    };
    # nixpkgs' backports, both released in 1.106.
    patches = [ ];
    vendorHash = "sha256-NCb6McDN52eo4QAeLyMTg7U7pNPeX91yy85LGv9sNJA=";

    passthru = old.passthru // {
      # Blueprint makes each of these a flake check. nixpkgs keeps them out of
      # the build because they are flaky, and some need a network the sandbox
      # lacks.
      tests = { };
      # Odd minor versions are Tailscale's unstable track.
      updater = flake.lib.updater {
        kind = "nix-update";
        args = [ "--version-regex=^v?(\\d+\\.\\d*[02468]\\.\\d+)$" ];
      };
    };

    meta = old.meta // {
      changelog = "https://github.com/tailscale/tailscale/releases/tag/v${finalAttrs.version}";
    };
  }
)
