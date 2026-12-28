# Tooling group: development CLI package bundles. Each bundle is gated by
# its own option so capability presets (dev, headless-mac) compose exactly the
# set they need. Language toolchains, LSPs, and formatters live in the
# `editor` group as per-language bundles (`editor.<language>.enable`).
{ lib, ... }:
{
  options.dotfiles.tooling = {
    essentials.enable = lib.mkEnableOption "basic command-line tools for search, file transfer, archives, just recipes and system administration";
    cli.enable = lib.mkEnableOption "additional command-line tools for development and server administration";
    network.enable = lib.mkEnableOption "network diagnostic tools";
    extras.enable = lib.mkEnableOption "extra dev utilities";
    debug.enable = lib.mkEnableOption "Linux tracing, profiling, and fuzzing tools";
    kube.enable = lib.mkEnableOption "my clusters in ~/.kube/config, switched with kubectx";
    appStoreConnect.enable = lib.mkEnableOption "asc, the App Store Connect CLI, with my API key for it and Apple's tools";
    aws.enable = lib.mkEnableOption "AWS CLI with my credentials from agenix";
    cloudflare = {
      cli.enable = lib.mkEnableOption "cf, the Cloudflare CLI, and its agent skill";
      apiToken.enable = lib.mkEnableOption "my scoped Cloudflare API token for cf, read from agenix on each run";
      terraformToken.enable = lib.mkEnableOption "the Cloudflare API token that clusters-work's Terraform and terraform/tunnels read from the agenix directory";
    };
    simpleStudio.enable = lib.mkEnableOption "SimpleStudio's App Store Connect key and distribution identity, which simple-pipe's TestFlight script signs and uploads with";
    celld.enable = lib.mkEnableOption "celld, the CLI for the cluster's celld fleets, and its agent skill";
    simslim.enable = lib.mkEnableOption "simslim, which cuts the memory of Apple's simulators (macOS with Xcode)";
    craft.enable = lib.mkEnableOption "craft, the CLI for the cluster's VM sandboxes, and its agent skill";
    clustersWorkKey.enable = lib.mkEnableOption "the clusters-work agenix key, which that repository's dev shell decrypts its secrets with";
    woodpecker.enable = lib.mkEnableOption "woodpecker-cli preconfigured against my CI server";
  };

  imports = [
    ./app-store-connect/default.nix
    ./aws.nix
    ./celld/default.nix
    ./cli.nix
    ./cloudflare/default.nix
    ./craft/default.nix
    ./clusters-work.nix
    ./debug.nix
    ./essentials.nix
    ./extras.nix
    ./kube.nix
    ./network.nix
    ./simplestudio.nix
    ./simslim.nix
    ./woodpecker.nix
  ];
}
