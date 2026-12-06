{
  flake,
  pkgs,
  pname,
}:
flake.lib.skillRepo {
  inherit pkgs pname;
  owner = "ibelick";
  repo = "skills";
  # extract-taste's canvas follows create-canvas, which it links to by
  # relative path.
  skills = [
    "create-canvas"
    "extract-taste"
  ];
  pins = ./sources.json;
}
