terraform {
  required_providers {
    hcloud = { source = "hetznercloud/hcloud", version = "~> 1.0" }
  }
}
variable "network_id" { type = number }
variable "server_type" { type = string }
variable "ssh_key" { type = string }
resource "hcloud_server" "app" {
  count       = var.nodes
  name        = "rack-${count.index}"
  server_type = var.server_type
  image       = "ubuntu-24.04"
  location    = "fsn1"
  ssh_keys    = [var.ssh_key]
  network { network_id = var.network_id }
  public_net {
    ipv4_enabled = false
    ipv6_enabled = false
  }
}
variable "nodes" {
  type    = number
  default = 2
}
variable "hourly_node_cost" { type = number }
output "estimated_monthly_compute" {
  value = var.nodes * var.hourly_node_cost * 730
}
