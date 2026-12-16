# /// script
# dependencies = ["pywebpush>=2,<3"]
# ///
import json
import os
import sys
from urllib.parse import urlsplit
from pywebpush import webpush

def deliver(request):
    subscription = request["subscription"]
    target = urlsplit(subscription["endpoint"])
    if target.scheme != "https" or target.username or target.port not in (443, None):
        raise ValueError
    if target.hostname not in os.environ["PUSH_HOSTS"].split(","):
        raise ValueError
    webpush(subscription_info=subscription, data=request["text"],
            vapid_private_key=os.environ["VAPID_KEY_FILE"],
            vapid_claims={"sub": os.environ["VAPID_SUBJECT"]}, timeout=5)

if __name__ == "__main__":
    try:
        deliver(json.load(sys.stdin))
    except Exception:
        sys.exit("Push delivery failed")
