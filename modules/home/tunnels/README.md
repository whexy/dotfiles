# Public tunnels

Each service a home publishes on the public internet gets a Cloudflare tunnel
of its own, at `https://<host>-<service>.clusters.work`
(`flake.lib.publicHost`, the one place these names are defined). Traffic goes
from Cloudflare straight to the host, never through the cluster.

A feature declares its tunnel in `dotfiles.tunnels.services` with a `service`
name and a loopback port. This module derives the tunnel, `<service>-<host>`,
and runs it as a user service with only that tunnel's token, from
`secrets/cloudflared-<tunnel>.age`. The token runs that one tunnel and can
change nothing else in the account. The ingress lives in the local cloudflared
config, so Cloudflare holds none. The host is `dotfiles.tunnels.hostName`,
which a standalone home sets itself.

A home without its token file fails evaluation, naming the file, unless it
sets `dotfiles.tunnels.enable = false`: its tunnels then exist but it runs
none. Homes parked without a post-quantum key (ellison, wsl, proxmox) set it
until their tokens are sealed.

## The tunnels in Cloudflare

OpenTofu in [`terraform/tunnels`](../../../terraform/tunnels) owns every tunnel
and its proxied CNAME. It reads them from the flake, `flake.lib.hostTunnels`,
so declaring a service is what creates its tunnel. Dropping one makes the plan
want to destroy it, which `prevent_destroy` refuses until the tunnel leaves
the state (`nix run .#host-tunnels -- state rm …`).

`packages/host-tunnels` runs OpenTofu with nixpkgs' Cloudflare provider
bundled. Run it on mudd, whose home decrypts the Cloudflare Terraform token
and the state's credentials:

- State is `tunnels/terraform.tfstate` in the private R2 bucket
  `dotfiles-tfstate`, locked with a lock file. It holds every tunnel's token.
- `secrets/terraform-state.age` holds the S3 credentials of the Account API
  Token `dotfiles terraform state (R2 dotfiles-tfstate)`, which may only read
  and write objects in that bucket. R2 derives them from the token: the
  access key ID is the token ID, the secret the SHA-256 of its value.

## Publish a new tunnel

Declare the service in a home and commit, then on mudd:

1. `nix run .#host-tunnels -- plan`, read the plan, then
   `nix run .#host-tunnels -- apply`. Apply then seals
   `secrets/cloudflared-<tunnel>.age` for every tunnel whose home has a
   post-quantum key and no token file yet.
2. For a tunnel new to `secrets/secrets.nix`, the seal prints the line to
   add, `"cloudflared-<tunnel>.age".publicKeys = tunnel "<user>@<host>";`.
   Add it and run `nix run .#host-tunnels -- seal`.
