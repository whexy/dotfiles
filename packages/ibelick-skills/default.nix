{
  flake,
  pkgs,
  pname,
}:
flake.lib.skillRepo {
  inherit pkgs pname;
  owner = "ibelick";
  repo = "skills";
  # extract-taste links by relative path to create-canvas, whose canvas it
  # follows, and to refine-taste, which iterates on what it extracts.
  skills = [
    "create-canvas"
    "extract-taste"
    "refine-taste"
  ];
  pins = ./sources.json;
}
