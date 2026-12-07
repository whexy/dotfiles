# Tooling group: development CLI package bundles. Each bundle is gated by
# its own option so capability presets (dev, dev-lite) compose exactly the
# set they need. Language toolchains, LSPs, and formatters live in the
# `editor` group as per-language bundles (`editor.<language>.enable`).
{ lib, ... }:
{
  options.dotfiles.tooling = {
    cli.enable = lib.mkEnableOption "everyday CLI tools";
    network.enable = lib.mkEnableOption "network diagnostic tools";
    extras.enable = lib.mkEnableOption "extra dev utilities";
    debug.enable = lib.mkEnableOption "Linux tracing, profiling, and fuzzing tools";
    kube = {
      enable = lib.mkEnableOption "my clusters in ~/.kube/config, switched with kubectx";
      clusters = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "clusters-work" ];
        description = ''
          Clusters to install, each read from `secrets/kube-<name>.age`. The
          kubeconfig must name its cluster, user, and context `<name>`.
        '';
      };
    };
    appStoreConnect.enable = lib.mkEnableOption "asc, the App Store Connect CLI, with my API key for it and Apple's tools";
    aws.enable = lib.mkEnableOption "AWS CLI with my credentials from agenix";
    cloudflare = {
      cli.enable = lib.mkEnableOption "cf, the Cloudflare CLI, and its agent skill";
      apiToken.enable = lib.mkEnableOption "my scoped Cloudflare API token for cf, read from agenix on each run";
      terraformToken.enable = lib.mkEnableOption "the Cloudflare API token that clusters-work's Terraform and terraform/tunnels read from the agenix directory";
    };
    simpleStudio.enable = lib.mkEnableOption "SimpleStudio's App Store Connect key and distribution identity, which simple-pipe's TestFlight script signs and uploads with";
    celld.enable = lib.mkEnableOption "celld, the CLI for the cluster's celld fleets, and its agent skill";
    clustersWorkKey.enable = lib.mkEnableOption "the clusters-work agenix key, which that repository's dev shell decrypts its secrets with";
    woodpecker = {
      enable = lib.mkEnableOption "woodpecker-cli preconfigured against my CI server";
      server = lib.mkOption {
        type = lib.types.str;
        default = "https://make.clusters.work";
        description = "Woodpecker server URL passed as WOODPECKER_SERVER.";
      };
    };
  };

  imports = [
    ./app-store-connect/default.nix
    ./aws.nix
    ./celld/default.nix
    ./cli.nix
    ./cloudflare/default.nix
    ./clusters-work.nix
    ./debug.nix
    ./extras.nix
    ./kube.nix
    ./network.nix
    ./simplestudio.nix
    ./woodpecker.nix
  ];
}
