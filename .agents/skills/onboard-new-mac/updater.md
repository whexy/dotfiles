# Dotfiles Updater.app

`/Applications/Dotfiles Updater.app` is a small signed C launcher
(`packages/dotfiles-upgraded/darwin-launcher/launcher.c`). It runs
`/run/current-system/sw/bin/dotfiles-upgraded-service`, waits, and starts it
again after it exits. Its only job is to be a fixed identity for TCC, macOS's
privacy permission system, which grants Full Disk Access to a code signature
at a path.

## Why Nix does not install it

- Store paths change on every upgrade, so a binary in the store would lose its
  grant at each one.
- The daemon's launchd plist (`modules/hosts/system/darwin.nix`) names no store
  path. If activation rewrote it, launchd would unload the daemon in the
  middle of the switch that daemon runs.
- The signing identity is a local asset, not in the flake and not in CI.

The entrypoint, the daemon binary and the plist are Nix-managed and update
themselves.

## Building it instead of copying it

Copying it from a Mac in the fleet keeps one signing identity across hosts.
To build it, use the persistent codesigning identity:

```sh
security find-identity -v -p codesigning
bash packages/dotfiles-upgraded/darwin-launcher/build.sh \
  /tmp/dotfiles-updater-production SIGNING_IDENTITY_HASH
```

The output directory must not exist yet, and the identity must not be `-`: an
ad-hoc signature keeps no grant across rebuilds. Never link the app out of a
user-writable checkout.

`scp -rp` can drop the launcher's executable bit, hence the explicit
`chmod 755` in the install. If launchd already failed to start a
non-executable launcher, `bootout` and `bootstrap` the job after fixing the
mode rather than `kickstart` it.

## When the app needs a hand again

The daemon runs with `--exit-after-switch`: after a successful switch it exits,
and the launcher starts the new system's entrypoint. Routine updates touch only
the Nix-managed parts. A manual step comes back only when:

- **Replacing the launcher.** Stop the daemon, replace the app, start it. Do
  not swap the binary under a live job.
- **Rotating the signing certificate, or after a macOS upgrade.** Check a full
  daemon-driven switch afterwards. The FDA probe under
  `packages/dotfiles-upgraded/fda-probe/` covers only part of the activation.
- **Changing the plist or turning auto-upgrade off.** An unattended switch that
  rewrites the plist can unload the job running it, so make the change with a
  switch by hand.

```sh
sudo launchctl bootout system/org.nixos.dotfiles-upgraded
sudo launchctl bootstrap system /Library/LaunchDaemons/org.nixos.dotfiles-upgraded.plist
```

The daemon's state machine, CI gating, backoff and rate limits are in
`packages/dotfiles-upgraded/README.md`; the launcher is in
`packages/dotfiles-upgraded/darwin-launcher/README.md`.
