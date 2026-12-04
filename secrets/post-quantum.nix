# Files moved to post-quantum recipients. checks/secrets-post-quantum fails
# when a file here has a classic recipient in secrets.nix or a classic stanza,
# and when a file whose recipients are all post-quantum is missing here, so a
# file joins this list when it switches and never leaves it.
[
  "ai-proxy-api-key.age"
  "app-store-connect-api-key.age"
  "atuin-key.age"
  "atuin-session.age"
  "aws-credentials.age"
  "beszel-token.age"
  "cf-access-dotfiles-id.age"
  "cf-access-dotfiles-secret.age"
  "cloudflare-api-token.age"
  "cloudflare-terraform-token.age"
  "github-runner-t3code.age"
  "kube-clusters-work.age"
  "magpie-api-key.age"
  "openai-api-key.age"
  "t3-push-host-token.age"
  "tailnet-relay-oauth.age"
  "upgrade-webhook-token.age"
  "wetype-asr-transcribe-token.age"
  "woodpecker-token.age"
]
