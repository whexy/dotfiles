# Authenticates with CLOUDFLARE_API_TOKEN, which packages/host-tunnels loads
# from the agenix secret cloudflare-terraform-token (mudd).
provider "cloudflare" {}
