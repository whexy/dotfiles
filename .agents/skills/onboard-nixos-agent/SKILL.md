---
name: onboard-nixos-agent
description: Set up a new NixOS machine for coding agents, from nothing to tested - an Incus VM or container, a Proxmox VM, or a physical machine - and retire one that is lost, sold or replaced. Use when adding or reinstalling a NixOS host with the agent cap, or when a machine must lose its access.
---

# Onboarding a NixOS agent machine

A machine joins the fleet in two places. The repository gets its host config,
its keys as secret recipients and its tunnel. The machine gets the system, a
tailnet login and a GitHub login of its own. After its first switch from a
master that has all of that, the auto-updater keeps it on master.

Each step says where it runs: **repo** is a checkout on mudd, which can rekey
secrets and own the tunnels; **new** is the new machine.

To remove one, go to [retire.md](retire.md).

## 1. Show one plan, then ask once

Find out what you can by reading (the hypervisor, the disks, free addresses),
then show the owner this and wait for a yes:

- Name, kind of machine, and the `hosts/` folder it copies.
- Which disk is erased, by model, serial number and size, and what is on it.
- The secrets it will decrypt: every group it joins in `secrets/secrets.nix`.
- What becomes public: `https://<name>-t3.clusters.work`.
- What the owner has to do: approve two logins in a browser, and set the
  firmware or hypervisor to start it after a power cut.

Committing, pushing and applying the tunnel plan need the owner's yes too.

## 2. Repo: add the host

Copy the machine it is most like, and drop what is about that one's hardware:

| Kind            | Copy     | Platform option                            |
| --------------- | -------- | ------------------------------------------ |
| Incus VM        | `phobos` | `platform.incusVm.enable`                  |
| Incus container | `deimos` | `incusContainer = true` in the host file   |
| Proxmox VM      | `mudd`   | `platform.qemuGuest.enable`                |
| Physical        | `seeley` | none; `disk-config.nix` and `hardware.nix` |

- Keep the `base`, `dev` and `agent` caps.
- If work outside Docker, such as a VM, needs more than a fifth of its memory,
  set `dotfiles.virtualization.docker.memoryCap`.
- Set both `stateVersion`s to the release you install.
- If it shares a public address with other tailnet nodes, give it a
  `dotfiles.network.tailscale.port` of its own.
- On a physical machine, name the disk in `disk-config.nix` by its
  `/dev/disk/by-id/` path. `/dev/sda` can be another disk after a reboot.
- Add it to `mesh` in `lib/t3.nix`, to `docs/src/data/hosts.ts`, and to the
  host list in `modules/home/agents/skills/web-preview/SKILL.md`.

## 3. Repo: make its keys, seal its secrets

An Incus machine makes its own keys when it first starts. Leave this step until
then: set `dotfiles.tunnels.enable = false;` in its home, push the host, do
step 4, then come back with the two `key.pub` files it wrote
(`secrets/README.md`) and drop that line.

For a Proxmox VM or a physical machine, make them here first, so that the first
boot decrypts everything. They stay in a folder only you can read until step 4
has moved them:

```sh
keys=$(umask 077; mktemp -d)
(umask 077; age-keygen -pq -o "$keys/host.txt"; age-keygen -pq -o "$keys/home.txt")
age-keygen -y "$keys/host.txt" > secrets/keys/<name>.pub
age-keygen -y "$keys/home.txt" > secrets/keys/whexy@<name>.pub
```

Never print the two `.txt` files.

Add `<name>` to `hosts` and `"whexy@<name>"` to `users` in
`secrets/secrets.nix`, `git add` the new files, and rekey:

```sh
cd secrets && agenix -r -i ~/.config/age/key.txt
```

The home fails evaluation until its tunnel's token is sealed. Follow
[Publish a new tunnel](../../../modules/home/tunnels/README.md#publish-a-new-tunnel)
for `t3-<name>`.

Run `just verify nixos`, then commit and push once the owner agrees. Wait for
CI to pass before you install: the updater follows master, so a machine that
master does not know yet cannot update.

## 4. Install

### Incus VM or container

`just build-incus-vm <name>` or `just build-incus-container <name>` builds the
image and prints the import commands for the Incus host. The VM's recipe asks
for a disk passphrase, so the owner runs it. A container also needs
`incus config set <name> boot.autostart=true`, or it stays off when its host
restarts; the VM's commands set that already.

### Proxmox VM or physical machine

Boot the machine from the NixOS installer ISO and give its `root` a password or
your SSH key. Read the disks before anything else:

```sh
ssh root@<address> 'lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,LABEL,MOUNTPOINTS; ls -l /dev/disk/by-id/; wipefs -n /dev/<disk>'
```

**Stop here unless all of these hold**, and show the owner what you read:

- The disk in the host's disko config is the one in the plan, by serial number.
- `lsblk` and `wipefs -n` show no partition or file system on it, or the owner
  has read what is there and said to erase this disk.
- The machine you reached is the new one, not one in use: its host name is
  `nixos`, the installer's.

The next command erases that disk without asking again. `--extra-files` copies
the keys onto the new system:

```sh
root=$(umask 077; mktemp -d)
install -D -m 600 "$keys/host.txt" "$root/etc/agenix/key.txt"
install -D -m 600 "$keys/home.txt" "$root/home/whexy/.config/age/key.txt"
nix run nixpkgs#nixos-anywhere -- --flake .#<name> --extra-files "$root" \
  --chown /home/whexy 1000:100 root@<address>
```

No machine here has been installed this way yet, so compare the flags with
`nixos-anywhere --help` first. Correct this section with what you learn.

Then delete `$keys` and `$root`.

## 5. New: log in to the tailnet

Use a bare `tailscale up`. With any flag, the first one drops the settings
NixOS applied (Tailscale SSH, the operator, routes) without an error:

```sh
sudo tailscale up
```

It prints a login URL for the owner. To join with nobody at a browser, have
the owner make a one-off auth key, ask for it with a secret prompt, and pass
the file so that the key is in no command line. The settings then need
applying again:

```sh
sudo tailscale up --auth-key=file:<file>
sudo systemctl restart tailscaled-set.service
```

If the network is not up yet, `tailscale up` waits; retry it every 30 seconds,
but stop on `invalid key`. Delete the file as soon as it has worked.

**Leave key expiry on.** The owner wants every machine to log in again now and
then. On the day the key expires the machine drops off the tailnet, and
Tailscale SSH and its T3 server with it, so `check-machine` warns 60 days
ahead. To renew the key:

```sh
sudo tailscale up --force-reauth
```

It refuses and prints the full command, which keeps the settings NixOS applied.
Run that one, and give the owner the login URL it prints.

Then pin its host key, so that every machine trusts it without asking: add the
first two words of its `/etc/ssh/ssh_host_rsa_key.pub` as `<name>` to
`machineHosts` in `lib/ssh-keys.nix`. A reinstalled machine has a new key, and
the others refuse it until that one is there.

## 6. New: check GitHub, sign in to the agents

GitHub needs no login. `gh`, git over HTTPS and Nix use the shared token in
`secrets/github-token.age`, which the machine decrypts once `whexy@<name>` is a
recipient. Do not run `gh auth login`.

Sign in to the agents that need a login of their own. Keep email, banking and
other personal accounts off the machine: agents can use every account on it.

## 7. Start after a power cut

- Physical: the owner sets "restore on AC power loss" to on in the firmware.
  The running system can neither set nor read it.
- Proxmox: `qm set <vmid> --onboot 1` on the Proxmox host.
- Incus: `boot.autostart`, from step 4.

## 8. Reboot once, then test

Reboot even when everything works. The user's services keep the groups and
memory limits they started with, and only a reboot shows that the machine
comes back by itself. Wait at most 10 minutes, and stop on `degraded` as well
as `running`:

```sh
ssh <name> sudo systemctl reboot
timeout 600 sh -c 'until ssh -o ConnectTimeout=5 <name> systemctl is-system-running | grep -E "running|degraded"; do sleep 10; done'
```

Every line must hold before you hand the machine over:

| Check               | Command on the new machine                                       | Good                                |
| ------------------- | ---------------------------------------------------------------- | ----------------------------------- |
| No failed units     | `systemctl --failed; systemctl --user --failed`                  | none                                |
| Tailscale settings  | `tailscale debug prefs`                                          | `RunSSH` true, `OperatorUser` whexy |
| Key expiry          | `tailscale status --json \| jq .Self.KeyExpiry`                  | a date months away                  |
| GitHub              | `gh auth status`                                                 | logged in through `GH_TOKEN`        |
| Git without SSH     | `git ls-remote https://github.com/whexy/dotfiles HEAD`           | a commit                            |
| Claude Code answers | `claude -p 'Reply with the host name' </dev/null`                | its name                            |
| Codex answers       | `codex exec 'Reply with the host name' </dev/null`               | its name                            |
| T3 Code             | `systemctl --user is-active t3code t3code-tailnet t3code-tunnel` | `active` three times                |
| Updater             | `jq '{phase, lastError}' /var/lib/dotfiles-upgraded/status.json` | `up-to-date`, no error              |

From another machine, open `https://<name>.at-basking.ts.net:35338` and
`https://<name>-t3.clusters.work`; both must answer.

Then link it to the other T3 servers by running `t3-mesh` on mudd, and give the
owner the link that `t3-pair <name>` prints. The last test is a first thread
there that names the machine.
