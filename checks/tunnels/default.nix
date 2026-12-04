# Runs a tunnel's service script with a made-up token: cloudflared must start
# the token's tunnel with the module's ingress and nothing but the token, and
# the script must fail, for its service to retry, until agenix writes it.
{ pkgs, ... }:
let
  inherit (pkgs) lib;
  publish = import ../../modules/home/tunnels/publish.nix { inherit lib pkgs; };
  tunnelId = "11111111-2222-3333-4444-555555555555";
  # A tunnel token is base64 JSON: account tag, tunnel ID and tunnel secret.
  token = builtins.toJSON {
    a = "0123456789abcdef0123456789abcdef";
    t = tunnelId;
    s = "bm90LWEtc2VjcmV0LW5vdC1hLXNlY3JldC1ub3QtYS1zZWNyZXQ=";
  };
  script = lib.getExe (publish {
    name = "t3code-tunnel";
    service = {
      hostname = "check-t3.clusters.work";
      port = 3773;
      path = null;
    };
    tokenFile = "\${XDG_RUNTIME_DIR}/agenix/cloudflared-t3-check";
  });
in
pkgs.runCommand "tunnels" { nativeBuildInputs = [ pkgs.gnugrep ]; } ''
  export HOME="$TMPDIR/home" XDG_RUNTIME_DIR="$TMPDIR/run"
  mkdir -p "$HOME" "$XDG_RUNTIME_DIR/agenix"

  if ${script} 2>missing.log; then
    echo "the script ran without its token" >&2
    exit 1
  fi
  grep -q "secret is not ready" missing.log

  printf '%s' ${lib.escapeShellArg token} | base64 -w0 >"$XDG_RUNTIME_DIR/agenix/cloudflared-t3-check"
  # The sandbox has no network, so cloudflared exits once it cannot find
  # Cloudflare's edge.
  timeout 60 ${script} >run.log 2>&1 || true
  cat run.log
  grep -q "Starting tunnel tunnelID=${tunnelId}" run.log
  if grep -q "No ingress rules" run.log; then
    echo "cloudflared ran without the module's ingress" >&2
    exit 1
  fi
  if grep -qi "cert" run.log; then
    echo "cloudflared looked for an origin certificate" >&2
    exit 1
  fi
  touch "$out"
''
