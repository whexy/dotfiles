# Tailnet relay

`dotfiles.tailnetRelay` puts a home that runs no Tailscale daemon (b3srv0 and
the shared servers mars and venus) on the tailnet as a userspace node,
`<hostName>` tagged `tag:tailnet-relay`, without root. The program is
[`packages/tailnet-relay`](../../../packages/tailnet-relay).

## What it relays

Forwards relay plain HTTP from a loopback port to a tailnet HTTPS origin,
opening the TLS themselves. A feature adds its own wherever the relay is on:

- Claude Code, Codex and agy reach CLIProxyAPI at its tailnet origin, with no
  Cloudflare Access (`dotfiles.llmGateways.relay`). OpenCode stays on the
  public origin, since its plugin does not check who holds the relay's port.
- Atuin syncs, `wechat` reaches the WeChat relay, `transcribe` reaches
  wetype-asr, and agents register the tldraw MCP server.
- `dotfiles-upgraded` subscribes to CI's announcements without
  `tailnet-relay-check`: they are signed, so whoever holds the port can only
  withhold them.

A SOCKS5 proxy (`proxy`, `127.0.0.1:47300`) reaches any tailnet address the
tag reaches, TCP only. kubectl uses it through each cluster's `proxy-url`,
and ssh through the `tailnet-relay-connect` `ProxyCommand` for the flake
hosts (but mars and venus) and any `*.at-basking.ts.net` host.

Serves (`serves`) relay the other way, from a port of the node's tailnet
addresses to a loopback service: sshd on mars and venus, and T3 Code on all
three. Targets must be loopback, so the node is no gateway into the host's
network.

- `tls` ends TLS with the node's MagicDNS certificate, as Tailscale Serve
  would.
- `http` relays requests rather than bytes and sets `X-Forwarded-Proto`,
  `-Host` and `-For`. T3 needs it: its clients sign each request's URL, which
  the server rebuilds from those headers.
- The tailnet policy is the only gate, so the service authenticates callers
  itself, as sshd and T3's pairing do. The relay's journal names each
  caller's node and login.

## Who can use the ports

Every user on the host can connect to a loopback port, and any user can bind
one the relay does not hold, so the check runs both ways:

- The relay accepts only connections whose client socket the kernel reports
  as its own user's. Anything running as that user is trusted.
- systemd user sockets hold the ports across relay restarts, and every client
  runs `tailnet-relay-check` (`checker`) before connecting, so another user
  who took a port gets nothing. kubectl skips it: it verifies the API server
  against the kubeconfig's CA.
- While the relay is down, agents and `wechat` refuse to start, `transcribe`
  runs only `--backend whisper`, and Atuin syncs nothing. None falls back to
  a public origin.
- Root on the host can take the node's identity from
  `~/.local/state/tailnet-relay` and reach whatever the policy grants the tag.

## Add a home

1. Once per tailnet, in the Tailscale admin console:
   - add `"tag:tailnet-relay": ["autogroup:admin"]` to `tagOwners`;
   - grant `{ "src": ["tag:tailnet-relay"], "dst": ["tag:services"], "ip": ["tcp:443", "tcp:6443"] }`
     (every tailnet UI and the Kubernetes API) and
     `{ "src": ["tag:tailnet-relay"], "dst": ["whexy@github"], "ip": ["tcp:22"] }`
     (ssh to the owner's machines);
   - grant callers of the serves access to `tag:tailnet-relay` on `tcp:22`
     and `tcp:35338`;
   - create an OAuth client that writes auth keys for the tag. Its secret is
     `secrets/tailnet-relay-oauth.age`.
2. Add the home to that secret's recipients and rekey
   ([secrets](../../../secrets/README.md)).
3. Set `dotfiles.tailnetRelay = { enable = true; hostName = "<host>-relay"; };`
   and switch. On first start the node mints its own preauthorized,
   non-ephemeral key, and needs the secret again only if its state is lost.

`journalctl --user -u tailnet-relay` then shows
`tailnet: up as <hostName>.at-basking.ts.net.`
