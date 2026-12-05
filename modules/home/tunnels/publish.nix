# The script a tunnel's user service runs. A plain function, so
# checks/tunnels runs it without evaluating a home.
{ lib, pkgs }:
{
  name,
  service,
  # Shell-expanded at run time: agenix's home paths start with a variable.
  tokenFile,
}:
let
  # Locally configured tunnels: Cloudflare holds no ingress for them.
  tunnelConfig = (pkgs.formats.yaml { }).generate "${name}.yml" {
    ingress = [
      (
        {
          inherit (service) hostname;
          service = "http://127.0.0.1:${toString service.port}";
        }
        // lib.optionalAttrs (service.path != null) { inherit (service) path; }
      )
      { service = "http_status:404"; }
    ];
  };
in
pkgs.writeShellApplication {
  inherit name;
  runtimeInputs = [ pkgs.cloudflared ];
  text = ''
    # agenix may decrypt after this starts; failing lets the service retry.
    token="${tokenFile}"
    if [ ! -s "$token" ]; then
      echo "${name}: secret is not ready: $token" >&2
      exit 1
    fi
    # --post-quantum refuses the classic P-256 fallback cloudflared otherwise
    # keeps; it holds over QUIC and the HTTP/2 a blocked UDP falls back to.
    exec cloudflared tunnel --no-autoupdate --post-quantum --config ${tunnelConfig} run --token-file "$token"
  '';
}
