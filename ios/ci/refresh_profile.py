# Use the newest active "NotTheNews AppStore" profile from App Store Connect, if there is one,
# so the workflow picks up a regenerated profile (for example after a capability is turned on).
import base64, os, sys, time
import jwt, requests

kid, iss = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
key = open(os.path.expanduser(f"~/private_keys/AuthKey_{kid}.p8")).read()
t = jwt.encode({"iss": iss, "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
               key, algorithm="ES256", headers={"kid": kid})
r = requests.get("https://api.appstoreconnect.apple.com/v1/bundleIds/734MQX9Z39/profiles", params={"limit": 200},
                 headers={"Authorization": "Bearer " + t}, timeout=60)
r.raise_for_status()
for p in sorted(r.json()["data"], key=lambda x: x["attributes"].get("createdDate") or "", reverse=True):
    at = p["attributes"]
    if at.get("profileType") != "IOS_APP_STORE" or at.get("profileState") != "ACTIVE" or at.get("name") != "NotTheNews AppStore":
        continue
    with open(sys.argv[1], "wb") as f:
        f.write(base64.b64decode(at["profileContent"]))
    print("Using the newest active NotTheNews AppStore profile:", p["id"])
    sys.exit(0)
print("No active NotTheNews AppStore profile found; keeping the profile from the repository secret.")
