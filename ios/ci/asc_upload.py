"""Upload the signed .ipa to App Store Connect / TestFlight with the App Store Connect API key.
Uses altool. If the app record does not exist yet, keeps the .ipa as an artifact and exits 0 with a warning."""
import os, subprocess, sys, time
import jwt, requests

ipa, build = sys.argv[1], sys.argv[2]
kid, iss, bid = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["BUNDLE_ID"]
key = open(os.path.expanduser(f"~/private_keys/AuthKey_{kid}.p8")).read()

def token():
    return jwt.encode({"iss": iss, "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": kid, "typ": "JWT"})

r = requests.get("https://api.appstoreconnect.apple.com/v1/apps", params={"filter[bundleId]": bid}, headers={"Authorization": "Bearer " + token()}, timeout=60)
apps = [a for a in r.json().get("data", []) if a["attributes"]["bundleId"] == bid]
if not apps:
    print(f"::warning::No App Store Connect app record for {bid} yet; the signed .ipa is kept as an artifact and was not uploaded.")
    sys.exit(0)
print("App record:", apps[0]["id"], apps[0]["attributes"]["name"])
res = subprocess.run(["xcrun", "altool", "--upload-app", "-f", ipa, "-t", "ios", "--apiKey", kid, "--apiIssuer", iss], capture_output=True, text=True)
print(res.stdout); print(res.stderr)
if res.returncode != 0 or "UPLOAD FAILED" in res.stdout + res.stderr:
    sys.exit(1)
print("Upload finished")
