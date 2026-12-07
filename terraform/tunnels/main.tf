# Each home publishes a loopback service (its T3 Code server, sheridan's
# spark-mcp) through a tunnel of its own, so traffic never passes through the
# cluster. modules/home/tunnels runs each with only its token and keeps the
# ingress in a local config, so the tunnel here holds none.
resource "cloudflare_zero_trust_tunnel_cloudflared" "host" {
  for_each = var.tunnels

  account_id = var.account_id
  name       = each.key
  config_src = "local"

  lifecycle {
    # Replacing a tunnel issues a new ID and token: the home's sealed token
    # would run a tunnel that no longer exists.
    prevent_destroy = true
  }
}

resource "cloudflare_dns_record" "host" {
  for_each = var.tunnels

  zone_id = var.zone_id
  name    = each.value.hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.host[each.key].id}.cfargotunnel.com"
  proxied = true
  # Proxied records always use automatic TTL.
  ttl = 1
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "host" {
  for_each = var.tunnels

  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.host[each.key].id
}
