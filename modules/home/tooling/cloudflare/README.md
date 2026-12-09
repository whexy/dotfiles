# Cloudflare CLI

The `dev` and `dev-lite` caps install `cf`, Cloudflare's CLI
([`packages/cf`](../../../../packages/cf), also run as `cloudflare`), and give
every agent Cloudflare's `cf-cli` skill. No host runs `cf auth login`: `cf`
signs in with one scoped API token, `secrets/cloudflare-api-token.age`
(`dotfiles.tooling.cloudflare.apiToken`). While that secret is not decrypted,
`cf` runs signed out and says so.

Inside a project that depends on `cf`, the global command hands off to the
project's npm-installed copy. On NixOS its prebuilt workerd (`cf dev`) runs
through nix-ld, which the `dev` cap enables.

## Provision the token

1. In the Cloudflare dashboard, under Manage Account → Account API Tokens,
   create a custom token for the account named in `default.nix`. Grant only
   what agents should do; reading is enough to start: Account Settings Read,
   Zone Read, DNS Read, and Workers Scripts Read, on all zones in the account.
   Editing the token's permissions later keeps its value, so the secret does
   not change.
2. On mudd or sheridan, from `secrets/`, paste the token into the editor that
   opens:

   ```sh
   agenix -e cloudflare-api-token.age -i ~/.config/age/key.txt
   ```

3. Commit the file and switch. `cf auth whoami` then reports
   `"tokenValid": true`.

To rotate, roll the token in the dashboard and repeat step 2.

## Terraform's token

clusters-work's Terraform and this repository's
[`terraform/tunnels`](../../../../terraform/tunnels) use a token of their own,
`secrets/cloudflare-terraform-token.age`, which
`dotfiles.tooling.cloudflare.terraformToken` decrypts to
`cloudflare-terraform-token` in the home's agenix directory. Only mudd's home
enables it.

The token can edit tunnels, Access, R2, DNS, certificates and API tokens;
clusters-work's `docs/cloudflare.md` lists its permissions and how to rotate
it. Cloudflare will not let a token create one that holds Account API Tokens,
so a replacement is made in the dashboard; rolling the token
(`cf accounts tokens roll`, signed in as itself) keeps its permissions.
