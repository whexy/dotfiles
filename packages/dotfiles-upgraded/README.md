# Auto-upgrade daemon

`dotfiles-upgraded` keeps one host converged on the upstream dotfiles
repository. CI announces each commit that passes on master, signed with
ML-DSA, and the daemon runs the platform's rebuild command for it as soon as
the announcement arrives. It never accepts an inbound connection, so it
reaches NAT'd laptops, Cloudflare-only hosts, and machines that were asleep
when a commit landed.

## Trust

Only CI's ML-DSA-87 signature moves a host. A quantum computer can forge
ed25519 signatures and the classic TLS that GitHub serves, so the daemon
takes no ed25519 signature and never asks GitHub which commit is current or
whether CI passed. GitHub only serves the source, and the signature names
the source tree's hash, which Nix checks.

1. The `announce` step of the push pipeline on master runs after every other
   step has passed. It signs `{repo, ref, sha, narHash, seq, time}` with the
   ML-DSA-87 key in the Woodpecker secret `rollout_mldsa_key`, `seq` being the
   pipeline number and `narHash` the NAR hash of the commit's source tree,
   which it reads from the commit's own git objects. It publishes the result
   with `dotfiles-upgraded announce` to the ntfy topic in `flake.lib.rollout`.
   The relay runs in the cluster (clusters-work, `docs/ntfy.md`); only the CI
   token may publish.
2. Each daemon holds a stream to the topic (`--notify-url`, with
   `since=latest`, so a host that reconnects gets the newest announcement it
   missed). It checks the signature against `--notify-mldsa-public-key`, the
   repo and the ref, and switches to
   `github:whexy/dotfiles/<sha>?narHash=<narHash>`. Nix rejects a download
   whose tree does not hash to `narHash`, so the signature covers what the
   host builds, not only the commit's name. The commit's inputs are pinned by
   narHash in its `flake.lock`, so they are checked the same way.

The relay is untrusted. It can delay or drop announcements but not forge one,
and it cannot roll a host back: the daemon takes an announcement only when its
`seq` is above the last one it took (`announcedSeq` in `state.json`), and CI
announces a commit only while it is still the tip of master, so a rerun of an
older pipeline is not announced under a newer number.

Announcing is a step of the push pipeline, so a failed announcement fails the
pipeline, and the next commit's announcement carries the host past it.

An announcement is about 7 KiB, past ntfy's default 4 KiB message limit, so
the relay raises `NTFY_MESSAGE_SIZE_LIMIT` (clusters-work, `docs/ntfy.md`).
Without that, `announce` fails and no host hears of the commit.

While the relay cannot be reached, a host stays where it is; it catches up on
the newest announcement once its stream returns. The relay keeps it for 30
days, and the nightly update lane announces a commit most days, so a host
that was off for longer catches up with the next one.

A host whose daemon predates ML-DSA rejects every announcement and catches up
only through that daemon's own GitHub poll, which a quantum computer can
forge from 2027-04-03. A host that returns after that date is switched by
hand to a known commit and its narHash, from the `switch starting` line a
current host's daemon logged, which names the flake ref it built:

```sh
nixos-rebuild switch --refresh --flake 'github:whexy/dotfiles/<sha>?narHash=<hash>#<host>'
```

## Cycle

An announcement switches the host to its commit, unless the host already runs
it or gave up on it. One at the `seq` last taken is the relay's replay, which
it sends on every connection: it confirms a host that runs its commit, and
resumes a switch to it that a restart or reboot cut off.

A failing switch retries with exponential backoff up to `--max-attempts`, then
the SHA joins a small ignore set. A transient fault and a genuinely broken
commit are indistinguishable by exit code, so retrying lets transients heal
while the ignore stops one bad commit from blocking the next one. Ignoring is
safe because CI announces only the branch tip: a skipped commit is simply
superseded.

The last _successfully applied_ SHA is what gets persisted, never the last one
seen. A host interrupted mid-switch retries rather than believing it converged.
A successful switch clears the ignore set.

The rebuild holds an exclusive advisory lock for its whole duration, so two
daemon cycles cannot race. A manual rebuild does not take this lock; the Nix
store's own locking serialises the builds. The lock wait obeys the switch
timeout and SIGTERM, and cancellation signals the rebuild's whole process group. Child stdout and stderr are folded into the
daemon's structured log, which is where an unattended failure leaves its trace.

The Linux units restart the daemon behind the same lock when a switch changes
them (`upgraderReload` in `fleet.nix`), so a new build replaces the daemon
only after the rebuild that delivered it has finished. SIGTERM only cancels the
daemon's context, so a restart that arrives as the lock is released still lets
it record that rebuild.

Waits are measured in wall-clock time, so a host that sleeps through one acts
within a minute of waking.

## State directory

`--state-dir` holds three files:

| File          | Purpose                                                                    |
| ------------- | -------------------------------------------------------------------------- |
| `state.json`  | ETag, last applied SHA, ignore set and reasons, undelivered failure report |
| `status.json` | health signal, rewritten after every cycle and around each attempt         |
| `lock`        | exclusive lock held during a rebuild                                       |

A missing or corrupt `state.json` starts fresh with a logged warning; refusing
to start would strand the host permanently. Both files are written through a
temporary file and renamed, so a crash mid-write cannot truncate them.

## Health

`status.json` is the only signal that an unattended host is still converging:

```json
{
  "updatedAt": "2026-09-17T04:24:03Z",
  "lastCheck": "2026-09-17T04:12:03Z",
  "phase": "up-to-date",
  "phaseSince": "2026-09-17T04:12:03Z",
  "tipSha": "…",
  "nextCheck": "2026-09-17T04:22:41Z",
  "lastSuccessSha": "…",
  "lastSuccessAt": "2026-09-17T04:12:03Z",
  "lastError": null,
  "consecutiveFailures": 0,
  "ignoredShas": [],
  "notify": {
    "connected": true,
    "lastEventAt": "2026-09-17T04:21:58Z",
    "announcedSeq": 4321
  }
}
```

`phase` says what the daemon is doing about `tipSha`, the commit CI last
announced, and `phaseSince` when it started:

| Phase           | Meaning                                                  |
| --------------- | -------------------------------------------------------- |
| `waiting`       | no announcement taken since the daemon started           |
| `up-to-date`    | the announced commit is applied                          |
| `switching`     | a rebuild of it is running                               |
| `retrying`      | a rebuild failed; the next attempt starts at `nextCheck` |
| `switch-failed` | every rebuild attempt failed                             |

`switch-failed` ignores the commit, so the host stays where it is until a
newer one is announced. The reason is persisted with the ignore set, so a
restarted daemon still reports it.

`notify` reports the stream. `lastEventAt` is the last line
the relay sent, keepalives included (every 45 seconds), so one more than a few
minutes old with `connected` true means a stalled stream the daemon has yet to
replace; the daemon replaces one silent for 3 minutes. A `connected` that stays
false means the host hears of no commit.

`nextCheck` is when the daemon next acts, and is null while a rebuild runs.
`lastCheck` and `nextCheck` change only when the daemon decides something;
while it waits, it rewrites the file every 2 minutes with only `updatedAt` and
`notify` changed. An `updatedAt` more than a few minutes old outside a rebuild
means the daemon has stopped, or the host has just woken and the daemon has yet
to catch up. The login banner (`packages/motd`)
shows this state on every host whose auto-upgrade is enabled.

Inspect it with:

```sh
jq . /var/lib/dotfiles-upgraded/status.json          # nixos and darwin
jq . "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-upgraded/status.json"
```

A rising `consecutiveFailures` with a non-null `lastError` is the condition
worth alerting on. Both are kept in memory and cleared only when the host
reaches the announced commit, so a host stranded behind an ignored commit
keeps reporting the failure that stranded it.

## Failure reports

When the daemon gives up on a commit after `--max-attempts` failed rebuilds, it
posts the commit, the last error, and the last 40 lines of rebuild output to
`--failure-webhook`. The webhook is the n8n workflow in
[`n8n/failure-report.json`](n8n/failure-report.json). It opens one GitHub issue
per commit, as the Whexy Bot GitHub App, and every further host that gives up
on the same commit adds a `+1` comment. The workflow finds the issue by a
hidden `<!-- dotfiles-upgraded sha=… -->` marker in its body among the open
issues. GitHub's issue list shows a new issue only seconds after it is opened,
so the workflow also remembers the issues it opened in the last hour. Once
that hour has passed, closing an issue lets a later failure on the same commit
open a new one.

Only rebuild failures are reported. A CI failure already shows on the commit,
and every host would report it.

Hosts carry the webhook's bearer token, `secrets/upgrade-webhook-token.age`,
not a GitHub credential. The report is saved in `state.json` until the webhook
accepts it, and delivery is retried every cycle. Only a `400`, `413` or `422`
drops it, because those mean the request itself is malformed. A newer failure
replaces an undelivered one.

The report cannot notice a daemon that has stopped, or a host that never sees a
new commit. `status.json` remains the signal for those.

### Deploying the workflow

The workflow references two n8n credentials by placeholder ID; replace them
with real IDs when importing it on the tailnet editor
(`https://n8n.at-basking.ts.net`):

- `WEBHOOK_CREDENTIAL_ID`, a Header Auth credential named
  `dotfiles-upgraded webhook token`: header `Authorization`, value
  `Bearer <token>`, where `<token>` is the decrypted
  `upgrade-webhook-token.age`.
- `GITHUB_APP_CREDENTIAL_ID`, the GitHub App API credential
  `GitHub Whexy Bot (whexy)`, which needs Issues: read and write on
  `whexy/dotfiles`. Issues come from the app's bot account, so GitHub notifies
  the repository's watchers; an issue opened with the owner's own token would
  not.

To rotate the token, re-encrypt the secret (`agenix -e
upgrade-webhook-token.age`) and update the Header Auth credential. Until both
match, reports wait in `state.json`.

## Flags

| Flag                           | Default                 | Meaning                                                 |
| ------------------------------ | ----------------------- | ------------------------------------------------------- |
| `--mode`                       | required                | `nixos`, `darwin`, or `home-manager`                    |
| `--configuration`              | required                | flake output name, e.g. `mudd` or `wenxuan@mars`        |
| `--state-dir`                  | required                | directory for the files above                           |
| `--notify-url`                 | required                | ntfy topic URL carrying CI's announcements              |
| `--notify-mldsa-public-key`    | required                | comma-separated base64 ML-DSA-87 keys; any one may sign |
| `--flake`                      | `github:whexy/dotfiles` | flake reference to switch to                            |
| `--repo`                       | `whexy/dotfiles`        | owner/name announcements must name                      |
| `--ref`                        | `master`                | branch announcements must name                          |
| `--max-attempts`               | `3`                     | switch attempts before a commit is ignored              |
| `--switch-timeout`             | `6h`                    | hard limit on a single rebuild                          |
| `--failure-webhook`            | none                    | URL to post a commit the host gave up on                |
| `--failure-webhook-token-file` | none                    | file holding that webhook's bearer token                |
| `--exit-after-switch`          | `false`                 | exit after a switch, for a supervisor to restart        |

The mode is configured rather than autodetected, so a misdetection cannot
switch a host the wrong way. The flake ref is pinned to the announced commit
and its source hash, so the host builds exactly what CI approved. The rebuild
command per mode:

```sh
nixos-rebuild switch --refresh --flake '<flake>/<sha>?narHash=<hash>#<configuration>'
darwin-rebuild switch --refresh --flake '<flake>/<sha>?narHash=<hash>#<configuration>'
nh home switch '<flake>/<sha>?narHash=<hash>' --refresh --no-nom -c <configuration> -b backup
```

`PATH` must contain `git` and Nix. Runtime failures are retried and recorded;
the process exits non-zero only on a bad configuration.

Build parallelism is not a flag: the daemon runs whatever rebuild it is given,
and the modules throttle it by exporting `NIX_CONFIG` (`max-jobs`, `cores`) in
the service environment, so an unattended rebuild is capped while a manual one
still uses the machine default. Where those builds run depends on the caller.
As root, Nix opens the store directly, so in `nixos` mode and for a root Home
Manager the builds run inside the daemon's own unit, which the modules give a
low CPU and I/O weight. `darwin-rebuild` and an unprivileged user go through
`nix-daemon` instead, which receives the settings over the socket and runs the
builds itself; only evaluation stays with the daemon.

`dotfiles-upgraded announce --url <topic URL> --sha <sha> --nar-hash <hash>
--seq <n> --mldsa-public-keys <keys>` is the CI side. It signs with the
ML-DSA-87 seed (base64, 32 bytes) in `ROLLOUT_MLDSA_KEY` and reads the relay's
token from `NTFY_ROLLOUT_TOKEN`. It refuses to publish when the seed's key is
not among the ones the hosts verify with, since they would reject what it
signs.

### Rotate the signing key

A host takes an announcement only from a key its current generation lists in
`flake.lib.rollout.mldsaPublicKeys`, and `announce` refuses a secret whose key
the commit does not list. So the new key is listed beside the old one first,
and signs only once every host carries that list.

`dotfiles-upgraded keygen` makes an ML-DSA-87 key. It writes the public key to
a file and the seed to stdout, which it refuses to do to a terminal, so the
seed is never shown or stored in the clear. It goes into the backup,
`secrets/rollout-mldsa-key.age`, encrypted to the editors' post-quantum keys:

```sh
nix build .#dotfiles-upgraded
result/bin/dotfiles-upgraded keygen --public-key-file packages/dotfiles-upgraded/rollout-mldsa87-next.pub |
  age -R secrets/keys/whexy@mudd.pub -R secrets/keys/whexy@sheridan.pub -o secrets/rollout-mldsa-key.age
```

1. Commit the new public key beside the old one in `mldsaPublicKeys`, with
   the new backup, and push. CI still signs with the old secret, which every
   host accepts.
2. Once every host runs that commit, move the new seed from the backup into
   the secret, from mudd or sheridan:

   ```sh
   age -d -i ~/.config/age/key.txt secrets/rollout-mldsa-key.age |
     woodpecker-cli repo secret update --repository whexy/dotfiles \
       --name rollout_mldsa_key --value @/dev/stdin
   ```

3. Commit the new key alone in `mldsaPublicKeys`, and push.

## Verification

```sh
nix build .#dotfiles-upgraded --no-link
```
