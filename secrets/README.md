# Secrets

agenix secrets, each encrypted to the post-quantum age key of every machine
that needs it. [`secrets.nix`](secrets.nix) lists each file's recipients.

Every machine decrypts with one identity, made by activation with
`age-keygen -pq` whenever it is missing:

- NixOS and nix-darwin hosts: `/etc/agenix/key.txt`, for system secrets.
- Homes, root homes included: `~/.config/age/key.txt`.

Each recipient is the `key.pub` beside that identity, copied to
`keys/<name>.pub` and named as in `secrets.nix`'s groups (`mudd`,
`whexy@mudd`). The classic keys the files were once encrypted to
(`/etc/ssh/ssh_host_ed25519_key`, `~/.ssh/agenix_ed25519`) may still be on
machines, but agenix no longer reads them.

## Edit a secret

The agenix CLI only looks for `~/.ssh/id_ed25519` and `~/.ssh/id_rsa`, so pass
the identity to every command, run from this directory:

```sh
agenix -e openai-api-key.age -i ~/.config/age/key.txt
```

mudd and sheridan are the editors: they decrypt every file, so they are where
files are rekeyed.

## Add a machine

1. Switch it once: activation writes its key. Before that first switch, make
   the same file by hand with age 1.3 or later:

   ```sh
   (umask 077; mkdir -p ~/.config/age && age-keygen -pq -o ~/.config/age/key.txt)
   age-keygen -y ~/.config/age/key.txt
   ```

2. Copy its recipient to `keys/` (for a NixOS or nix-darwin host,
   `/etc/agenix/key.pub` too), and add it to `secrets.nix`'s groups, or take
   it out of `offline`.
3. Rekey on mudd or sheridan:

   ```sh
   agenix -r -i ~/.config/age/key.txt
   ```

## Remove a machine

Dropping a recipient does not revoke what that machine already decrypted, and
the classic copies of every file in git history stay open to a quantum
attacker. Rotate the secret too.
