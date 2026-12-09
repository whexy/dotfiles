# Terminal

Ghostty, tmux, zellij and Rex. Only Rex needs more than its options say.

## Rex remote access

Rex clients reach a host at `https://<MagicDNS name>:7297`, the port they try
for a bare host name (`dotfiles.network.tailscale.rex`). Rex for iOS still
asks for an account, so add a host there as `<user>@<MagicDNS name>`.

Rex has no authentication of its own. Who gets a shell, as the primary user,
depends on the server behind the route:

| Host              | Server                                                              | Who gets a shell                                                                     |
| ----------------- | ------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Mac (`gui` cap)   | the Rex app's server, behind Tailscale Serve on its Unix socket     | every device the tailnet ACL lets reach the Mac on 7297                              |
| NixOS (`dev` cap) | Rex's login server                                                  | only the `whexy@github` login                                                        |
| WSL               | the personal server on `127.0.0.1:7297`, served by the Windows node | every device the ACL lets reach `whexygamemaster` on 7297, and every Windows process |
| mars, venus       | the personal server on its own tsnet node, `<host>-rex`, port 443   | every caller the tailnet policy lets reach `tag:tailnet-relay` on 443                |

On mars and venus clients add `https://<host>-rex.at-basking.ts.net`. That
node joins with the [tailnet relay](../tailnet-relay/README.md)'s OAuth client
secret, so it carries the relay's tag. A switch never restarts a running
personal server, since a restart ends every session; it takes a new Rex at its
next start.

There is no public tunnel: without authentication in Rex, one would give
anyone a shell.

### The Macs' host list

Every Mac with the app declares the other homes as Rex hosts in
`~/.config/rex/init.lua`, labelled with their host names, from each home's
`dotfiles.terminal.rex.route`. That is the tailnet route above by default, or
an `ssh://` alias a standalone home sets itself (proxmox). b3srv0 has no
route on purpose, so no Mac's Rex knows it.

A host added by hand in the app wins over a declared one with the same label
until it is removed in the app.

### T3 Code

T3 Code's "Open in Rex" runs `rex` on the T3 host to create the session, and
the Mac's app opens it from its host list. So every home that runs the
[T3 server](../t3code/README.md) needs a Rex server of its own
(`dotfiles.terminal.rex.local`): the T3 server turns on the personal server
on Linux homes without Rex's login server.
