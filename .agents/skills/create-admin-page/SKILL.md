---
name: create-admin-page
description: Add authenticated dashboard views and actions in this Rack API template.
---

Register the page in RackApi::Admin::PAGES. Select only necessary fields. Escape values in views/admin.erb. Put writes in FORMS and Management::Execute with explicit dry-validation rules.

Test anonymous, reader, invalid CSRF and authorized cases on disposable data. Run make test-browser with the local platform and inspect mobile layout. Review visual changes before updating a baseline.
