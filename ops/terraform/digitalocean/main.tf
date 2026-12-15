terraform {
  required_providers {
    digitalocean = { source = "digitalocean/digitalocean", version = "~> 2.0" }
  }
}
variable "region" { type = string }
variable "version_slug" { type = string }
resource "digitalocean_kubernetes_cluster" "app" {
  name    = "rack"
  region  = var.region
  version = var.version_slug
  node_pool {
    name       = "apps"
    size       = "s-2vcpu-4gb"
    node_count = var.nodes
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
