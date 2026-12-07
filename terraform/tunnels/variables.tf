variable "account_id" {
  type = string
}

variable "zone_id" {
  description = "Zone of clusters.work, where flake.lib.publicHost puts every public name."
  type        = string
}

variable "tunnels" {
  description = "flake.lib.hostTunnels: every tunnel a home declares, by name, with its public name and the home that runs it."
  type = map(object({
    hostname = string
    home     = string
  }))
}
