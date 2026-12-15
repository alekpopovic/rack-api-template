import json
import re
from urllib.parse import urlencode
from urllib.request import Request, HTTPRedirectHandler, build_opener

OPERATIONS = OPERATIONS_JSON


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def call(base, key, operation, record_id="", body=None, headers=None, query=None):
    method, path = OPERATIONS[operation]
    if "{id}" in path and not re.fullmatch(r"[A-Za-z0-9_-]+", record_id):
        raise ValueError("Invalid ID")
    url = base.rstrip("/") + path.replace("{id}", record_id)
    if query:
        url += "?" + urlencode(query)
    data = None if body is None else json.dumps(body).encode()
    fields = {"Api-Key": key, "Content-Type": "application/json", **(headers or {})}
    return build_opener(NoRedirect).open(Request(url, data, fields, method=method), timeout=20)
