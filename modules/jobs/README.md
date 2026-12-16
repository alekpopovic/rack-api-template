# Jobs

Run `bin/module install jobs` and `bin/module doctor`. Restart both processes.
The profile sets JOBS_ENABLED. Run make db-migrate before activation.

Install jobs, migrate and restart workers. Use bin/flow TENANT start < plan.yaml then bin/flow TENANT status ID. Pause and resume gate new dispatches. Supply event ID NAME and approve ID NODE from trusted automation. The scheduler advances persisted runs in locked transactions. Individual batches retain their own pause controls.
