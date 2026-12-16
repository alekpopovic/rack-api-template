---
name: create-search
description: Add tenant search facets and reindexing in the Rack API template.
---

# Create Search

Review modules/search and RecordRepository#list. Index only approved fields and hydrate hits against the active tenant scope. Exercise stale IDs, empty searches, SQL fallback and rebuild ordering. Check Meilisearch task completion before switching traffic. Run spec/search_spec.rb.
