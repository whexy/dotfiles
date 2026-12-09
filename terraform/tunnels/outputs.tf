output "tokens" {
  description = "Token of each tunnel, by name: the content of secrets/cloudflared-<tunnel>.age, which `nix run .#host-tunnels -- seal` writes."
  value       = { for name, t in data.cloudflare_zero_trust_tunnel_cloudflared_token.host : name => t.token }
  sensitive   = true
}
