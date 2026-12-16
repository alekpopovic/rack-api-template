---
name: create-generator
description: Add a scaffold to the Ruby generator in the Rack API template.
---

# Create Generator

Follow bin/generate and bin/templates. Validate snake_case names before writing files, reject collisions and align namespaces with config/boot.rb. Generate in a temporary project, eager load it and extend spec/generator_spec.rb with failure and repeat-run cases.
