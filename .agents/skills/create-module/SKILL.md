---
name: create-module
description: Add optional Rack modules and their boot hooks in this Rack API template.
---

Use bin/generate module NAME. Existing names install the module into config/modules.json. Scaffold in a disposable checkout if only the generated files are wanted.

Declare requires, settings and credentials in modules/NAME/module.json. Read switches in RackApi::Settings. Keep optional gems lazy. Test cycle rejection, disabled boot and enabled behavior with spec/modules_spec.rb. Run bin/module doctor without printing values.
