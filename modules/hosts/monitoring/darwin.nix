{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.monitoring;
  nodeExporter = config.services.prometheus.exporters.node;
in
{
  config = lib.mkMerge [
    # Export metrics
    (lib.mkIf cfg.nodeExporter.enable {
      services.prometheus.exporters.node = {
        enable = true;
        listenAddress = "127.0.0.1";
        port = 9100;
      };

      # Work around nix-darwin string comparison: the existing system user has
      # /private/var/… but the module defaults to /var/… (a symlink on macOS).
      users.users._prometheus-node-exporter.home = lib.mkForce "/private/var/lib/prometheus-node-exporter";
    })

    # The cluster scrapes the exporter over the tailnet, so it listens on the
    # Tailscale address instead of every network the Mac joins. tailscaled may
    # have no address yet at boot; the script then fails and KeepAlive retries.
    (lib.mkIf (cfg.nodeExporter.enable && config.dotfiles.network.tailscale.enable) {
      launchd.daemons.prometheus-node-exporter.script = lib.mkForce ''
        address=$(${lib.getExe' config.services.tailscale.package "tailscale"} ip -4) || exit 1
        exec ${lib.getExe nodeExporter.package} --web.listen-address="$address:${toString nodeExporter.port}"
      '';
    })

    (lib.mkIf cfg.beszel.enable {
      age.secrets.beszel-token.file = ../../../secrets/beszel-token.age;

      # nix-darwin has no beszel module; run the agent as a root launchd daemon.
      launchd.daemons.beszel-agent = {
        script = ''
          token=${config.age.secrets.beszel-token.path}

          # PathState starts the daemon once agenix has created the secret.
          # Keep this check for an empty or concurrently replaced file.
          if [ ! -s "$token" ]; then
            echo "Secret is not ready: $token" >&2
            exit 1
          fi

          # Source TOKEN (hub universal token) decrypted by agenix.
          loaded=$(${pkgs.coreutils}/bin/cksum < "$token")
          set -a
          . "$token"
          set +a

          ${lib.getExe' pkgs.beszel "beszel-agent"} &
          agent=$!
          trap 'kill "$agent" 2>/dev/null; exit 0' TERM INT

          # agenix decrypts in its own launchd daemon, which can finish after
          # this one starts, and launchd sees no change when agenix swaps the
          # /run/agenix link. Exit when the token changes; PathState starts
          # the agent again on the new one.
          while kill -0 "$agent" 2>/dev/null; do
            ${pkgs.coreutils}/bin/sleep 30 &
            wait $!
            if [ "$(${pkgs.coreutils}/bin/cksum < "$token" 2>/dev/null)" != "$loaded" ]; then
              echo "beszel-token changed; restarting the agent" >&2
              kill "$agent"
              wait "$agent"
              exit 0
            fi
          done
          wait "$agent"
        '';
        serviceConfig = {
          KeepAlive.PathState.${config.age.secrets.beszel-token.path} = true;
          EnvironmentVariables = {
            KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBlZA5rswnKHS8M8ZMxqTxlJ8FM0Y9Pt9jrt52kGfC3m";
            HUB_URL = "https://if.clusters.work";
            PORT = "45876";
          };
          StandardOutPath = "/var/log/beszel-agent.log";
          StandardErrorPath = "/var/log/beszel-agent.log";
        };
      };
    })
  ];
}
