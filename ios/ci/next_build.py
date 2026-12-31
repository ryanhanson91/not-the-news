# Use the requested build number if it is higher than every build in App Store Connect; otherwise use the next available one.
import os, sys, time
import jwt, requests

kid, iss, bid = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["BUNDLE_ID"]
key = open(os.path.expanduser(f"~/private_keys/AuthKey_{kid}.p8")).read()

def get(url, params=None):
    t = jwt.encode({"iss": iss, "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                   key, algorithm="ES256", headers={"kid": kid})
    if not url.startswith("http"):
        url = "https://api.appstoreconnect.apple.com" + url
    r = requests.get(url, params=params, headers={"Authorization": "Bearer " + t}, timeout=60)
    if r.status_code != 200:
        sys.exit(f"GET {url} failed: {r.status_code} {r.text}")
    return r.json()

apps = [a for a in get("/v1/apps", {"filter[bundleId]": bid})["data"] if a["attributes"]["bundleId"] == bid]

highest = 0
for a in apps:
    url = "/v1/builds"
    params = {"filter[app]": a["id"], "limit": 200, "fields[builds]": "version"}
    while url:
        b = get(url, params)
        for item in b["data"]:
            first = item["attributes"]["version"].split(".")[0]
            if first.isdigit():
                highest = max(highest, int(first))
        url = (b.get("links") or {}).get("next")
        params = None

requested = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] else 1
print(max(requested, highest + 1))
