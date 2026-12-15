---
name: upgrade-template
description: Rehearse or apply upstream template upgrades to a generated application, preserving local features, data and configuration.
---
Read docs/upgrades.md and identify the old and new template commits in the local Git object database.
Confirm the worktree is clean. Inspect the upstream diff and migration sequence, including generated resource tables and typed references.
Run bin/upgrade-template OLD NEW for a three-way check. Inspect conflicts and excluded files separately.
Use --apply when the task requests an upgrade. Review the staged result before running application code.
Run make routes check test-contract deploy-check and test generated clients against an isolated application. Never print environment files or replace credentials.
Report schema sequencing and rollback limitations. Do not infer deployment authorization from an upgrade request.
