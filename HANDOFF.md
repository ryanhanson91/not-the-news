# Not The News — hand-off for Grok bot

One repo, three parts:

| Folder | What it is | How it ships |
|---|---|---|
| `ios/` | Native SwiftUI iPhone app (iOS 17+). No web views, no Claude, no account needed. | `.github/workflows/ios.yml` → TestFlight |
| `web/` | Web home: landing page (`/`), full web reader (`/app/`), privacy, support, and the open data (`/api/`). | GitHub Pages, deployed by `refresh.yml` |
| `pipeline/` | Node 22 scripts, zero dependencies, that rebuild `web/api/feed.json` from official sources. | `.github/workflows/refresh.yml`, every 2 hours |

The app and the web reader both read `https://<domain>/api/feed.json`. The app also ships a copy of the feed so it works offline on first launch, and keeps its own archive of every item it has seen.

**Nothing is ever deleted.** Items that leave the live feed are appended to `web/api/archive/items.json` (plus `viral.json`, `debunk.json`, and a daily snapshot in `web/api/archive/days/`), committed to git.

**The Swift code has not been compiled yet.** It was written without a Mac. The first CI run is the first compile; expect a few small fixes. The pipeline has 12 passing tests, including a full offline end-to-end run.

---

## Fill these in (search the repo for each placeholder)

| Placeholder | Where | What to put |
|---|---|---|
| `com.minimalstylepublishing.notthenews` | `ios/project.yml`, `ios/ci/ExportOptions.plist`, `ios/Products.storekit`, `Store/AppConfig.swift` | Keep, unless the App Store record uses another bundle ID. |
| MSP intro | `ios/NotTheNews/App/MSPIntro.swift` | Replace **byte for byte** with `MSPIntro.swift` from MSPIntroKit. Add `MSP_Intro.mp4` (and `MSP_Intro_Landscape.mp4`) to `ios/NotTheNews/Resources/`. The app calls `MSPIntro(onFinish:)`; if the kit's initializer differs, change the one call in `App/NotTheNewsApp.swift`. |
| Domain | `web/CNAME`, `ios/NotTheNews/Info.plist` (`NTNFeedURL`) | Placeholder is `notthenews.minimalstylepublishing.com`. Add a CNAME DNS record to `<github-user>.github.io`. The site uses root paths, so it needs its own domain (not a `github.io/<repo>` subpath). |
| `APP_STORE_ID` / `APP_STORE_URL` | `web/index.html` (meta `apple-itunes-app` and the `APP_STORE_URL` constant) | Fill in once the app has an App Store record. Until then the buttons say "Coming soon". |
| `SUPPORT_EMAIL` | `web/support.html` | A real inbox for corrections. |
| Freeborn County CivicClerk tenant | `pipeline/config/places.json` | `freeborncomn` is a guess. Check the county's CivicClerk portal address and fix it, or the county meeting connector quietly returns nothing. |

## Secrets

iOS (same names as the other MSP apps): `DIST_P12_BASE64`, `DIST_P12_PASSWORD`, `PROFILE_BASE64`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`. Team ID and profile name are read from the profile, so no extra secret is needed. Name the App Store profile `NotTheNews AppStore` (or anything; CI uses the name inside the profile).

Pipeline (all optional; each source skips itself cleanly when its key is missing):

| Secret | Used for | Get it |
|---|---|---|
| `CONGRESS_API_KEY` | New laws, bills, floor actions | api.congress.gov sign-up (free). Falls back to `DEMO_KEY`, which is rate-limited. |
| `GOOGLE_FACTCHECK_KEY` | Debunked tab (ClaimReview fact-checks) | Google Cloud, enable Fact Check Tools API (free). |
| `OPENSTATES_API_KEY` | State bills | open.pluralpolicy.com (free). |
| `ANTHROPIC_API_KEY` | Only to write the plain-language Viral check cards. Without it, viral stories still appear with their source spread, just without the written card. | console.anthropic.com. Model set by `ANTHROPIC_MODEL`, default `claude-haiku-5-5`. End users never need Claude. |

## GitHub settings

1. Settings › Pages › Source: **GitHub Actions**. Add the custom domain, tick Enforce HTTPS.
2. Settings › Actions › General › Workflow permissions: **Read and write** (the refresh job commits the feed and archive).
3. Run **Refresh the feed and publish the site** once by hand with "Run every source now" ticked.
4. Run **iOS build to TestFlight** by hand, or push to `ios/`.

## App Store Connect

- Two auto-renewing subscriptions in one group "Not The News Plus": `com.minimalstylepublishing.notthenews.plus.monthly` ($4.99/mo) and `…plus.yearly` ($47.99/yr). Prices in the app come from the store.
- Privacy: no data collected (everything stays on the phone). `PrivacyInfo.xcprivacy` is included.
- Category: News. Age rating: 12+ (news content).
- Encryption: `ITSAppUsesNonExemptEncryption` = NO is set.

## What's in the app

Tabs: **Today** (lead story, live debt ticker, happening now, what's likely next, key dates, viral check, debunked, every level), **Brief** (what's new since your last visit; top five free, full brief with Plus), **Government** (City, County, State, Federal, World; federal sections for open comment periods, rules taking effect, new laws, floor moves; money and debt), **Congress** (left-right meter for the House, Senate, President and Court; every member; profiles with a transparent score, scorecards from left and right, attendance, promises, wealth), **Checks** (viral stories rated with left/center/right coverage; debunked claims).

You (sheet): profile, place, interests, front-page levels, good-news mode, daily brief notification, watchlist with add-to-calendar, archive search, Plus, and the Plus tools (property tax projector, impact report, before-the-meeting agendas, Bill X-ray in each bill).

Every item links to its official source, which opens in Safari. Background refresh (`<bundleID>.refresh`) keeps the feed current.

## Local checks

```
cd pipeline && npm test            # 12 tests
cd pipeline && npm run check       # full run against live sources, writes nothing
cd web && python3 -m http.server   # landing at /, reader at /app/
```
