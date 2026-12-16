---
name: optimize-docker
description: Inspect Compose limits and scoped image cleanup in the Rack API template.
---

# Optimize Docker

Run make disk-usage cleanup-preview resource-report with the intended PROJECT. Compare CPU and memory to Compose limits. Confirm the selected builder is private before pruning. Keep volumes, unrelated projects and shared builders intact. Exercise the image with make smoke.
