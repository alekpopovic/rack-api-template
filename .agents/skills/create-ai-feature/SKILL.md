---
name: create-ai-feature
description: Add tenant-scoped inference or retrieval in the Rack API template.
---

# Create AI Feature

Start with RackApi::Assistant in modules/ai. Reserve budget before each provider request and test exhaustion with spec/assistant_spec.rb. Stream split SSE frames and test malformed responses. Restrict retrieval to the caller tenant, a consistent vector dimension and approved documentation. Use synthetic inputs to check redaction.
