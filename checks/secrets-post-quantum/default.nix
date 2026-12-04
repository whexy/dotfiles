# The post-quantum ratchet over secrets/post-quantum.nix: every file listed
# there names only age1pq1 or age1tagpq1 recipients in secrets.nix and holds
# exactly that many post-quantum stanzas, and every file whose recipients are
# all post-quantum is listed.
{ pkgs, perSystem, ... }:
let
  inherit (pkgs) lib;
  rules = import ../../secrets/secrets.nix;
  migrated = import ../../secrets/post-quantum.nix;

  isPq = key: lib.hasPrefix "age1pq1" key || lib.hasPrefix "age1tagpq1" key;
  allPq = name: lib.all isPq rules.${name}.publicKeys;

  problems =
    map (name: "${name} is listed but not in secrets.nix") (
      lib.filter (name: !(rules ? ${name})) migrated
    )
    ++ map (name: "${name} is listed but secrets.nix gives it classic recipients") (
      lib.filter (name: rules ? ${name} && !allPq name) migrated
    )
    ++ map (name: "${name} has only post-quantum recipients; list it in post-quantum.nix") (
      lib.filter (name: allPq name && !(lib.elem name migrated)) (lib.attrNames rules)
    );

  checked = lib.filter (name: rules ? ${name}) migrated;
  args = lib.concatMap (name: [
    "${../../secrets + "/${name}"}"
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
