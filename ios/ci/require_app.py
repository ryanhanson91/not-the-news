# Fail unless the App Store Connect app record exists.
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

if not apps:
    sys.exit(f"No App Store Connect app record for {bid}; not uploading.")
