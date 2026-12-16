---
name: create-alert
description: Define and test Prometheus alert rules in the Rack API template.
---

# Create Alert

Edit ops/alerts.yml or ops/infra-rules.yml. Choose a sustained threshold from the service objective, add a runbook and check grouping in ops/alertmanager.yml. Run promtool check rules and use promtool test rules with firing and recovery fixtures. Use a local receiver for delivery tests.
