---
name: create-terraform
description: Extend a Terraform provider configuration in the Rack API template.
---

# Create Terraform

Choose the target directory under ops/terraform. Compare inputs with its environment profile and keep state and credentials private. Run terraform fmt -check, terraform init -backend=false and terraform validate in an isolated copy. Review replacements and recurring resources before any apply.
