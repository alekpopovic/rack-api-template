---
name: create-event-store
description: Extend transactional record history in the Rack API template.
---

# Create Event Store

Trace RECORD_EVENT_STORE and migration 013. Write snapshots within the record transaction. Test rollback, replay before and after an update, tenant boundaries and purge redaction with disposable PostgreSQL.
