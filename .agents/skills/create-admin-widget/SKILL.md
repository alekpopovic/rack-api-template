---
name: create-admin-widget
description: Add a permission-aware dashboard widget in the Rack API template.
---

# Create Admin Widget

Start in RackApi::Dashboard and views/admin.erb. Restrict the data source by role, protect writes with CSRF checks and escape labels. Include loading, unavailable and read-only states. Add browser assertions in spec/browser/admin.cjs and check both locales.
