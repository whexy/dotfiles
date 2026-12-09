# T3 Code

`dotfiles.t3code` installs T3 Code and, where `server.enable` is set, runs its
server. The `dev`, `dev-lite` and `sysadmin` caps turn it on.

## Where a server is reached

The server listens only on loopback, at port 3773, and is published three
ways:

| Route   | URL                                            | Where                                                               |
| ------- | ---------------------------------------------- | ------------------------------------------------------------------- |
| Tailnet | `https://<MagicDNS name>:35338`                | hosts on Tailscale (`server.tailnet.enable`)                        |
| Relay   | `https://<host>-relay.at-basking.ts.net:35338` | homes with a tailnet relay and no Tailscale (`server.relay.enable`) |
| Public  | `https://<host>-t3.clusters.work`              | every server, once its home has the tunnel's token                  |

A relay server gets its URL as `T3CODE_TAILNET_URL` and reports it to clients
as its tailnet route. The public route is the `t3code-tunnel` user service
([public tunnels](../tunnels/README.md)). Pairing is the only gate in front of
it: the mobile app cannot sign in to Cloudflare Access, and the web client's
cross-origin requests would be redirected to its login page.

Standalone homes have no `osConfig`, so a standalone host that runs the server
enables it, its tailnet route and `dotfiles.tunnels.hostName` itself (b3srv0,
mars and venus off the tailnet, proxmox on it). Their user services start at
boot only with lingering, which the server turns on.

## Pair a client

Run `t3-pair [host]` and open the link it prints. It prefers the public URL
whenever that answers. A client paired over the public URL learns the
server's Tailscale route and puts it first, so it stays on the tailnet where
that works. Paired over Tailscale, a client never learns the public URL.

## The server package

Every host runs whexy/t3code's server, `packages/t3code-fork`: the
fork's `t3-server` output unchanged (x86_64-linux and aarch64-darwin), so
hosts substitute the path the fork's CI pushed to `whexy-t3code.cachix.org`.
The input does not follow our nixpkgs, which would change that path.
A standalone home lists the substituter in its own `nix.conf`, which the
daemon honours only for a trusted user; a root home always is.

`flake.nix` pins the input to a `self-hosted-nightly` commit, never to the
branch, which the fork rebases onto each upstream nightly. The fork's CI
starts the `pin-t3code-fork` step in `.woodpecker.yml` with that commit as
`T3CODE_FORK_REV`. The step pins it only while it is the fork's head and its
server is in Cachix for both systems, and moves the preview browser and
`t3code-desktop-nightly` with it. No T3 pin moves otherwise.

To pin by hand, lock with an empty fetcher cache:

```sh
XDG_CACHE_HOME=$(mktemp -d) nix flake update t3code-fork
```

Nix caches a source's hash by commit alone, and a checkout of the fork hashes
differently from GitHub's tarball (it lacks the directories of `.repos`'
submodule links), so a home that evaluated a checkout locks a hash CI
rejects.

## Managed policy

No policy lives in this repository. Each server follows `policy.url`, by
default `https://t3-policy.clusters.work/dotfiles.json`, which the policy
editor at `https://t3-policy.at-basking.ts.net/` publishes.

- Each start runs `t3code-policy resolve`: it fetches the policy (retrying for
  30 s), checks it with the `t3` about to run, and keeps it as the last good
  copy in `~/.local/state/t3code-policy/policy.json`. When the URL fails, the
  server loads that copy; with no valid policy at all, it runs with none.
- Every 2 minutes `t3code-policy update` asks for a changed policy and
  restarts a running server when a new one passes the check. It never starts
  a stopped server.
- An invalid policy (`stale-invalid`) or a 404/410 (`stale-missing`) restarts
  nothing and alerts WeChat once; an unreachable URL is silent.

`t3code-policy status` shows what the last start decided, the last update,
and what the running server loaded. Logs: the journal, or
`~/Library/Logs/t3code.log` and `~/Library/Logs/t3code-policy.log` on macOS.

The last good copy is user-writable, so an agent could swap in another valid
policy; the check at every start keeps it to valid ones.

## Claude's gateway models

T3's Claude model picker also lists every model the selected gateway serves:
Claude Code reports them at initialize
([`claude-code/models.nix`](../agents/claude-code/models.nix)). A new
gateway model appears from the second Claude session after it is served,
since the first refreshes `~/.claude/cache/gateway-models.json`. With the
claude.ai login selected, the picker lists only Claude's own models.

CLIProxyAPI reports models under encoded IDs (`claude-fable-5-dd-` and the
original ID reversed), so thread metadata shows those slugs.

## Push notifications

Every server publishes agent activity to `https://t3-push.clusters.work`,
which sends the fork iOS app's notifications and Live Activity
(`server.push.enable`). Without a readable `t3-push-host-token` the server
starts without push and logs `t3-push: host token unreadable`.

## Desktop app

The `gui` cap installs the desktop app (`desktop.enable`):

- Linux: `t3code-desktop-nightly`, the fork's AppImage at the nightly the
  pinned server builds, with its updater off. Until the fork releases that
  nightly, the previous pin stays.
- macOS: activation installs the fork's signed app at
  `/Applications/T3 Code (Nightly).app` when it is missing or not the fork's;
  it then updates itself. Secrets upstream's app kept in the keychain are
  entered again once.

Wherever the server service runs, the app is only its client. Pair it once:
run `t3-pair` and paste the link under Settings → Connections → Add
environment.
