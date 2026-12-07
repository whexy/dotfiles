# terraform/tunnels formats and validates offline with the provider
# host-tunnels bundles, so CI catches a nixpkgs bump that breaks it.
{ pkgs, ... }:
let
  tofu = pkgs.opentofu.withPlugins (providers: [ providers.cloudflare_cloudflare ]);
in
pkgs.runCommand "host-tunnels" { nativeBuildInputs = [ tofu ]; } ''
  cp -r ${../../terraform/tunnels} tunnels
  chmod -R u+w tunnels
  export HOME="$TMPDIR" TF_DATA_DIR="$TMPDIR/data"
  tofu -chdir=tunnels fmt -check -diff
  tofu -chdir=tunnels init -backend=false -input=false >/dev/null
  tofu -chdir=tunnels validate
  touch "$out"
''
