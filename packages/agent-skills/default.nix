# Every skill in the repo in one tree, as no single home has it. The update
# driver builds it after bumping a package that ships skills, so a patch the
# bump breaks fails there instead of on a host's switch.
{
  pkgs,
  perSystem,
  flake,
  ...
}:
let
  inherit (pkgs) lib;
  skills = import ../../modules/home/agents/skill-tree/build.nix { inherit pkgs; };

  features = map (file: import file { inherit pkgs perSystem flake; }) (
    flake.lib.importDir ../../modules/home { pattern = "/skills.nix"; }
  );
  merge =
    key:
    lib.foldl' (
      acc: feature:
      let
        new = feature.${key} or { };
        both = lib.intersectLists (lib.attrNames acc) (lib.attrNames new);
      in
      assert lib.assertMsg (both == [ ]) "${key}.${toString both} comes from two skills.nix files";
      acc // new
    ) { } features;
in
(skills.build {
  packages = lib.concatMap (feature: feature.packages or [ ]) features;
  local = merge "local";
  override = merge "override";
  docs = merge "docs";
}).overrideAttrs
  {
    # The skill sources are the same on every system; one is enough.
    meta.platforms = [ "x86_64-linux" ];
  }
