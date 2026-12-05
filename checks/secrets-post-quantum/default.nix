# Every age file in secrets/ is listed in secrets.nix, names only age1pq1 or
# age1tagpq1 recipients there, and holds exactly that many post-quantum
# stanzas. An unlisted file fails too, since nothing else would check it.
{ pkgs, perSystem, ... }:
let
  inherit (pkgs) lib;
  dir = ../../secrets;
  rules = import (dir + "/secrets.nix");
  files = lib.attrNames (
    lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".age" name) (builtins.readDir dir)
  );

  isPq = key: lib.hasPrefix "age1pq1" key || lib.hasPrefix "age1tagpq1" key;
  classic = name: lib.filter (key: !isPq key) rules.${name}.publicKeys;

  problems =
    map (name: "${name} is not in secrets.nix") (lib.filter (name: !(rules ? ${name})) files)
    ++ map (name: "${name} is in secrets.nix but not in secrets/") (
      lib.filter (name: !(lib.elem name files)) (lib.attrNames rules)
    )
    ++ map (name: "${name} has classic recipients in secrets.nix: ${toString (classic name)}") (
      lib.filter (name: classic name != [ ]) (lib.attrNames rules)
    );

  checked = lib.filter (name: rules ? ${name}) files;
  args = lib.concatMap (name: [
    "${dir + "/${name}"}"
    (toString (lib.length rules.${name}.publicKeys))
  ]) checked;
in
pkgs.runCommand "secrets-post-quantum" { } ''
  status=0
  ${lib.concatMapStrings (p: ''
    echo ${lib.escapeShellArg p} >&2
    status=1
  '') problems}
  ${lib.optionalString (checked != [ ]) ''
    ${lib.getExe perSystem.self.agenix-pq-check} ${lib.escapeShellArgs args} || status=1
  ''}
  if [ "$status" -ne 0 ]; then
    exit 1
  fi
  touch "$out"
''
