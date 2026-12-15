"""Run after make generate-client platform-token from the repository root."""

from pathlib import Path
import json
import uuid

from clients.client import call

headers = dict(line.split(": ", 1) for line in Path("tmp/platform/headers").read_text().splitlines())
key = headers.pop("Api-Key")
base = "http://127.0.0.1:3000"
with call(base, key, "post_api_v1_jobs", headers=headers,
          body={"external_ids": [str(uuid.uuid4())], "priority": 3}) as response:
    job_id = json.load(response)["data"]["id"]
for attempt in range(6):
    with call(base, key, "get_api_v1_jobs_id_events", job_id, headers=headers) as stream:
        for line in stream:
            if line.startswith(b"data: "):
                job = json.loads(line[6:])
                print(job["state"], job["progress"])
                if job["state"] not in ("queued", "running"):
                    raise SystemExit(0 if job["state"] == "completed" else 1)
raise SystemExit("Batch still running")
