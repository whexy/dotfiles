terraform {
  # use_lockfile (S3 backend locking without DynamoDB) needs 1.10.
  required_version = ">= 1.10, < 2.0"

  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
      # packages/host-tunnels bundles nixpkgs' provider, so flake.lock picks
      # the version; read the plan after a nixpkgs bump moves it.
      version = ">= 5.27, < 6.0"
    }
  }
}
