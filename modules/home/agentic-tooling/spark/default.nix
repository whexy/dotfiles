# Spark's skill, which drives the `spark` CLI Spark Desktop installs.
{
  config,
  lib,
  pkgs,
  perSystem,
  flake,
  ...
}:
lib.mkIf config.dotfiles.agenticTooling.spark.enable {
  dotfiles.agents.skills = import ./skills.nix { inherit pkgs perSystem flake; };
}
