# Developer accounts

Install portal, migrate and restart. Require OIDC with a tenant-bound claim rule for portal:create and portal:read. Use /docs with Api-Key and bearer identity. POST /api/v1/portal with {"action":"sandbox"} to test authorization without account writes. Register first. Issue replaces only the current subject's read-only records key. Subscribe stores interest in records for the tenant's configured webhook dispatcher. It does not accept arbitrary delivery URLs. GET returns usage and the current key ID. Idempotency headers are rejected to avoid secret replay.

Run bin/generate-client and distribute clients/client.rb, client.py and client.ts through the authenticated download service of your choice.

```ruby
request = Net::HTTP::Get.new(URI.join(origin, "/api/v1/portal"))
request["Api-Key"] = key
request["Authorization"] = "Bearer #{token}"
```
```python
requests.get(origin + "/api/v1/portal", headers={"Api-Key": key, "Authorization": "Bearer " + token}, timeout=5)
```
```js
await fetch('/api/v1/portal', {headers: {'Api-Key': key, Authorization: 'Bearer '+token}})
```
