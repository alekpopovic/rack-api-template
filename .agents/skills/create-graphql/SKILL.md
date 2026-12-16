---
name: create-graphql
description: Extend the optional GraphQL record schema in the Rack API template.
---

# Create GraphQL

Edit modules/protocols/schema.rb and the V1 graph controller. Batch identifiers with GraphQL::Dataloader. Keep repository construction inside Database.resource with the authenticated tenant. Enforce field permissions before loading data. Exercise denied queries, missing records, aliases and complexity limits with modules/protocols/check.rb under the generated module bundle.
