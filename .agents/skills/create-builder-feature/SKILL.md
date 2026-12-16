---
name: create-builder-feature
description: Add a project option to both ZIP builders in the Rack API template.
---

# Create Builder Feature

Start with config/generator.json, cli/rack-api-template and web/profile.ts. Decide whether the option is a module alias or a standalone flag. Keep the Python form and the browser allowlist in sync. Exercise bash spec/builder.sh and make check-builder. Inspect the archive before and after bin/initialize-profile.
