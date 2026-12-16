---
name: create-notification
description: Implement a notification delivery adapter in the Rack API template.
---

# Create Notification

Use modules/notifications/boot.rb and spec/notifications_spec.rb. Resolve destinations inside the tenant adapter. Exercise default inbox behavior and opted-out users. Check provider-level failure even on HTTP success. Queue only the event ID and retry failed channels without replaying successful ones.
