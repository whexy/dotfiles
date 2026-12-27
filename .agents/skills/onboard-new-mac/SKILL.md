---
name: onboard-new-mac
description: Set up a new or wiped Mac as a dotfiles host, from a fresh macOS install to its first nix-darwin switch and a working auto-updater. Use when adding a Darwin host, bootstrapping a Mac, replacing Dotfiles Updater.app, or debugging a Mac whose auto-updater never switches.
---

# Onboarding a new Mac

A Mac joins the fleet in two places. The repository gets its host config and
its keys as secret recipients. The Mac gets Homebrew, Nix, the updater app
and one switch run by hand. After that switch, the auto-updater keeps it on
master.

Do the steps in order. Each one says where it runs: **repo** is a checkout on
a machine that can rekey secrets (mudd or sheridan), **Mac** is the new Mac.

## 1. Repo: add the host

Copy the Mac it should match and adjust its hardware:

```sh
cp -R hosts/chicago hosts/<name>
```

Keep the `base` cap, which turns automatic upgrades on. Add the
host wherever a feature it shares lists its hosts (video editing; see its
README under `modules/home/agentic-tooling`), and to
`docs/src/data/hosts.ts`.

## 2. Mac: install Homebrew

nix-darwin's Homebrew module stops activation when Homebrew is missing.
Homebrew's installer also installs the Command Line Tools, which give the Mac
a real `git`; Nix needs it to fetch the flake's `git+https` input.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

## 3. Mac: install upstream Nix

nix-darwin manages the Nix daemon itself and refuses to activate next to
Determinate Nix. If `/usr/local/bin/determinate-nixd` exists, remove that Nix
first with `sudo /nix/nix-installer uninstall --no-confirm`.

Install Nix with the NixOS installer:

```sh
curl -sSfL https://channels.nixos.org/nix-latest/nix-installer -o /tmp/nix-installer.sh
sudo sh /tmp/nix-installer.sh install --no-confirm
```

This Nix has flakes off, so the commands below turn them on.

## 4. Mac: make its two keys

Each key is an `age-keygen -pq` identity, which needs age 1.3 or later, from
nixpkgs. Activation would make the same files, but the first switch needs
them in the secrets already:

```sh
keygen=$(/nix/var/nix/profiles/default/bin/nix --extra-experimental-features 'nix-command flakes' \
  build --no-link --print-out-paths nixpkgs#age)/bin/age-keygen
sudo sh -c "umask 077; mkdir -p /etc/agenix && chmod 755 /etc/agenix &&
  $keygen -pq -o /etc/agenix/key.txt && $keygen -y /etc/agenix/key.txt > /etc/agenix/key.pub &&
  chmod 644 /etc/agenix/key.pub"
(umask 077; mkdir -p ~/.config/age && "$keygen" -pq -o ~/.config/age/key.txt &&
  "$keygen" -y ~/.config/age/key.txt > ~/.config/age/key.pub && chmod 644 ~/.config/age/key.pub)
cat /etc/agenix/key.pub ~/.config/age/key.pub
```

Send back only these two `age1pq1` lines. A private key pasted into a chat is
leaked: delete it and generate a new one.

## 5. Repo: add the recipients, rekey, push

Save the host key as `secrets/keys/<name>.pub` and the home key as
`secrets/keys/whexy@<name>.pub`, then add `<name>` to `hosts` and
`"whexy@<name>"` to `users` in `secrets/secrets.nix`. The recipient groups are
built from those two sets. Then rekey:

```sh
cd secrets && agenix -r -i ~/.config/age/key.txt
```

The copied config also runs a public tunnel for the T3 server, and the host
fails evaluation until that tunnel's token is sealed. On mudd, `git add` the
new files, then follow
[Publish a new tunnel](../../../modules/home/tunnels/README.md#publish-a-new-tunnel)
for `t3-<name>`.

Push the host, its keys and the sealed token together. This must be on master,
with CI passed, before step 9. The updater follows master, and a first
switch from a master without this host's auto-upgrade turns the updater off
for good, with no error.

## 6. Mac: check the network

A fresh Mac's IPv6 can be far slower than its IPv4, and Nix then stalls on
cache downloads. On Chicago a 167 MB NAR (a package archive from a binary
cache) took 2.3 s over IPv4 and moved 3.4 MB in 20 s over IPv6. Compare
both:

```sh
for f in -4 -6; do
  curl $f -s -o /dev/null -m 20 -w "$f %{size_download} B in %{time_total}s\n" \
    https://cache.nixos.org/nar/0kmksjic5aminchbymynjpkd0ymn37shlkqhrqcn1raifah7k26x.nar.zst
done
```

A healthy link fetches all 29613890 bytes in under a second each way. If IPv6
is slow, turn Wi-Fi off and on (that fixed Chicago). If it is still slow, run
`sudo networksetup -setv6off Wi-Fi` until step 10 has passed, then
`sudo networksetup -setv6automatic Wi-Fi`.

## 7. Mac: install the updater app

`/Applications/Dotfiles Updater.app` is the one part Nix cannot install: it
holds the Full Disk Access grant that the updater daemon needs, under a fixed
path and signature. [updater.md](updater.md) says why.

1. On the new Mac, turn on System Settings → General → Sharing → Remote Login.
2. On a Mac already in the fleet:
   ```sh
   scp -rp '/Applications/Dotfiles Updater.app' whexy@<new-mac-ip>:/tmp/
   ```
3. On the new Mac:
   ```sh
   sudo ditto '/tmp/Dotfiles Updater.app' '/Applications/Dotfiles Updater.app'
   sudo chown -R root:wheel '/Applications/Dotfiles Updater.app'
   sudo chmod -R go-w '/Applications/Dotfiles Updater.app'
   sudo chmod 755 '/Applications/Dotfiles Updater.app/Contents/MacOS/dotfiles-updater-launcher'
   codesign --verify --strict '/Applications/Dotfiles Updater.app'
   ```
4. System Settings → Privacy & Security → Full Disk Access → **+**, add
   `/Applications/Dotfiles Updater.app` and switch it on. The copied app does
   not bring the grant from the other Mac. Grant only the app, not Bash or Nix
   binaries.

## 8. Mac: build the system

Build as root, so that Nix uses the flake's binary caches:

```sh
sudo -H /nix/var/nix/profiles/default/bin/nix \
  --extra-experimental-features "nix-command flakes" \
  build --accept-flake-config \
  --option stalled-download-timeout 30 --option connect-timeout 15 \
  github:whexy/dotfiles#darwinConfigurations.<name>.system \
  --out-link /tmp/<name>-bootstrap
```

On Chicago this fetched 3.9 GiB and built about 350 derivations locally. Our
own packages, overlaid packages and a few that Hydra skips have no cached
Darwin builds, so a new Mac compiles what the other Macs compiled long ago.

When a run ends with `no substituter that can build it`, a download failed:
run it again, and it continues from what it already fetched. Do not add
`--fallback`, which builds such packages from source (Codex, with its
Chromium dependencies).

## 9. Mac: switch

Move aside the files the installers wrote that nix-darwin manages, then
activate the build:

```sh
for f in /etc/bashrc /etc/zshrc /etc/zshenv /etc/zprofile /etc/shells \
         /etc/nix/nix.conf /etc/nix/nix.custom.conf; do
  [ -e "$f" ] && [ ! -L "$f" ] && sudo mv "$f" "$f.before-nix-darwin"
done
sys=$(readlink /tmp/<name>-bootstrap)
sudo /nix/var/nix/profiles/default/bin/nix-env -p /nix/var/nix/profiles/system --set "$sys"
sudo "$sys/activate"
```

The switch sets the hostname to `<name>` and installs every service,
including the updater daemon. Later switches by hand are
`sudo darwin-rebuild switch --flake github:whexy/dotfiles#<name>`.

Then pin its host key in the repo, so that every machine trusts it without
asking: add the first two words of the Mac's `/etc/ssh/ssh_host_rsa_key.pub` as
`<name>` to `machineHosts` in `lib/ssh-keys.nix`. A wiped Mac has a new key, and
the others refuse it until that one is there.

## 10. Mac: what only the person at the Mac can do

- Sign in to Tailscale. Activation prints the login URL, and warns that Rex
  could not be published on port 7297 until then.
- Run `t3-pair`, and paste the link into T3 under Settings → Connections → Add
  environment.
- Approve Karabiner: System Settings → General → Login Items & Extensions →
  Driver Extensions → Karabiner-DriverKit-VirtualHIDDevice, then Privacy &
  Security → Input Monitoring → Karabiner-Core-Service. Until then
  `systemextensionsctl list` shows the driver as `activated waiting for user`.
- Turn Remote Login off again.

## 11. Check the updater

The updater switches only to master commits that pass CI. After the next
one, its log needs a `switched` line and `status.json` a matching
`lastSuccessSha`:

```sh
tail -n 80 /var/log/dotfiles-upgraded.log
jq . /var/lib/dotfiles-upgraded/status.json
```

A running job is no proof: the switch in step 9 ran on the terminal's
permissions, not the app's. When it never switches, see
[troubleshooting.md](troubleshooting.md).

## When an agent drives the Mac over SSH

- From another Mac's agent session, Nix's own `ssh` cannot reach LAN
  addresses (macOS Local Network privacy blocks it). Use `/usr/bin/ssh`.
- Ask for the login password through a secret prompt, and pass it to
  `sudo -S` from that file. Homebrew's installer cannot take a password over
  SSH, so have the person run step 2 at the Mac.
- Run steps 8 and 9 detached (`sudo -b nohup bash -c '… > log 2>&1'`): a
  closed SSH session kills a foreground build. Report progress every few
  minutes instead of waiting in silence.
- The Mac's login shell is zsh, which does not split `$var` into words:
  write PIDs and flags out, or run scripts with `bash`.
- Restarting Wi-Fi can change the Mac's address; `ping <name>.local` finds it
  again.
