{ pkgs }:
let
  inherit (import ../ai-quota-popup/shared.nix) apiUrl;
in
pkgs.writeShellApplication {
  name = "ai-quota";
  # Set here rather than as a session variable, which agents' non-interactive
  # shells may lack. Python finds no CA bundle of its own on every machine.
  text = ''
    export AI_QUOTA_URL="''${AI_QUOTA_URL-${apiUrl}}"
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt}"
    exec ${pkgs.python3}/bin/python3 -I ${./ai_quota.py} "$@"
  '';
  meta = {
    description = "Print what is left of each AI provider's quota";
    platforms = pkgs.lib.platforms.unix;
  };
}
