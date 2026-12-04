# Files moved to post-quantum recipients. checks/secrets-post-quantum fails
# when a file here has a classic recipient in secrets.nix or a classic stanza,
# and when a file whose recipients are all post-quantum is missing here, so a
# file joins this list when it switches and never leaves it.
[
  "app-store-connect-api-key.age"
  "aws-credentials.age"
  "beszel-token.age"
  "cloudflare-api-token.age"
  "github-runner-t3code.age"
  "rex-package-netrc.age"
  "woodpecker-token.age"
]
