terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}
variable "ami" { type = string }
variable "private_subnet" { type = string }
variable "security_groups" { type = list(string) }
resource "aws_instance" "app" {
  count                       = var.nodes
  ami                         = var.ami
  instance_type               = "t3.small"
  subnet_id                   = var.private_subnet
  vpc_security_group_ids      = var.security_groups
  associate_public_ip_address = false
  metadata_options { http_tokens = "required" }
  root_block_device { encrypted = true }
  tags = { Name = "rack-${count.index}" }
}
variable "nodes" {
  type    = number
  default = 2
}
variable "hourly_node_cost" { type = number }
output "estimated_monthly_compute" {
  value = var.nodes * var.hourly_node_cost * 730
}
