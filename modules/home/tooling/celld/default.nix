# celld, the CLI for the cluster's celld fleets, with the esbuild it bundles
# Workers with. It holds no credentials: clusters-work's recipes load a
# fleet's bucket keys from the cluster for each command.
{
  config,
  lib,
  pkgs,
  perSystem,
  flake,
  ...
}:
{
  config = lib.mkIf config.dotfiles.tooling.celld.enable {
    home.packages = [
      perSystem.self.celld
      pkgs.esbuild
    ];
    dotfiles.agents.skills = import ./skills.nix { inherit pkgs perSystem flake; };
  };
}
