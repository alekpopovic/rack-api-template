---
name: verify-compatibility
description: Reproduce a platform compatibility matrix row in the Rack API template.
---

# Verify Compatibility

Read the include list in .github/workflows/test.yml. Match the Ruby version and pass POSTGRES_TEST_IMAGE, REDIS_TEST_IMAGE and module names to bin/check-combination. It archives HEAD. Verify the change is committed before interpreting a passing result.
