---
name: create-grpc
description: Add a loopback gRPC service to the Rack template in the Rack API template.
---

# Create gRPC

Preserve field numbers in modules/protocols/status.proto. Regenerate stubs via status.py and exercise an ephemeral RPC using uv run modules/protocols/status.py --test. Check deadlines and upstream unavailability. The insecure listener belongs on loopback. Treat remote exposure as a separate transport and authentication change.
