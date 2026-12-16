---
name: create-job-lock
description: Serialize competing database maintenance jobs in the Rack API template.
---

# Create Job Lock

Read JobLock and its worker callers. Keep lock acquisition and release on the same database connection. Test contention and exceptions with separate connections, then verify a different schema can proceed.
