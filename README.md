# FinanceMail

Native SwiftUI iOS app that connects to Gmail (read-only), polls for bank/UPI/card alerts, extracts spends on-device, and shows lists + insights charts.

No backend. Tokens stay in Keychain (via Google Sign-In + local cache). Transactions are stored with SwiftData.

## Prerequisites

| Requirement | Notes |
|---|---|
| macOS with **Xcode** (full app, not only Command Line Tools) | App Store → Xcode, then open once to finish install |
| Apple ID in Xcode | Xcode → Settings → Accounts (free Personal Team works for device installs) |
| iPhone (recommended) or Simulator | Developer Mode on for physical devices |
| Google Cloud project | Gmail API + iOS OAuth client |
| [xcodegen](https://github.com/yonaskolb/XcodeGen) | `brew install xcodegen` (used to regenerate the `.xcodeproj`) |

Verify Xcode tooling:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
xcodebuild -version
```

## Google Cloud setup

1. Create a project at [Google Cloud Console](https://console.cloud.google.com/).
2. Enable **Gmail API**.
3. Configure **OAuth consent screen** (External → Testing):
   - Add scope: `https://www.googleapis.com/auth/gmail.readonly`
   - Add your Gmail address as a **Test user**
4. Create credentials → **OAuth client ID** → Application type **iOS**
   - Bundle ID: `com.hemanthk.FinanceMail` (must match Xcode)
5. Copy the **Client ID** (looks like `123456789-abc.apps.googleusercontent.com`).

### Wire the Client ID into this app

Edit both:

1. [`Config.xcconfig`](Config.xcconfig)

```xcconfig
GOOGLE_CLIENT_ID = 123456789-abc.apps.googleusercontent.com
GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.123456789-abc
```

2. [`FinanceMail/Config/GoogleServiceConfig.plist`](FinanceMail/Config/GoogleServiceConfig.plist) — same values under `CLIENT_ID` and `REVERSED_CLIENT_ID`.

The reversed client ID is the Client ID with `.apps.googleusercontent.com` removed and prefixed by `com.googleusercontent.apps.`.

Then regenerate / rebuild:

```bash
xcodegen generate
```

## Open and run

```bash
cd /path/to/ios-local-sandbox
xcodegen generate
open FinanceMail.xcodeproj
```

In Xcode:

1. Select the **FinanceMail** scheme.
2. Signing & Capabilities → choose your **Team**.
3. Pick a Simulator (e.g. iPhone 17) or your plugged-in iPhone.
4. Press **Run** (⌘R).

### First launch on a physical iPhone

1. Unlock the phone and tap **Trust** if prompted.
2. If install is blocked: Settings → General → VPN & Device Management → trust your Apple ID.
3. Enable Developer Mode if iOS asks (Settings → Privacy & Security).
4. Free Personal Team apps expire after ~7 days — re-run from Xcode to refresh.

### What you should see

- **Spends** — sample transactions on first launch (for UI/charts without Gmail).
- **Insights** — today / 7-day / 30-day totals, daily bars, category donut, top merchants.
- **Gmail** — Connect → Sync. Successful live sync replaces sample rows.

## App architecture

```
Gmail OAuth (Google Sign-In)
        ↓
Gmail API poll (users.messages.list / get)
        ↓
TransactionParser (amount, merchant, channel, category)
        ↓
SwiftData Transaction store
        ↓
Spends list + Insights (Swift Charts)
```

Key folders:

- `FinanceMail/Auth` — Google Sign-In + Keychain token cache
- `FinanceMail/Gmail` — REST client for Gmail API
- `FinanceMail/Parsing` — rule-based Indian bank/UPI/card parsers
- `FinanceMail/Features` — Spends, Insights, Connect Gmail UI

## Local build check (CLI)

```bash
xcodegen generate
xcodebuild -project FinanceMail.xcodeproj -scheme FinanceMail \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

## Common blockers

| Symptom | Fix |
|---|---|
| Sign-In button disabled / config warning | Client ID still placeholder in `Config.xcconfig` |
| OAuth error / redirect fails | Bundle ID mismatch or missing reversed Client ID URL scheme |
| `access_denied` / app not verified | Add the account as an OAuth **test user** |
| Empty sync | Inbox may not match the spend query; try pull-to-refresh after bank alerts arrive |
| Cannot install on phone | Select a Team in Signing; trust developer certificate on device |

## Out of scope (later)

- Backend + Gmail Pub/Sub push
- Budgets, multi-account, App Store Google verification for sensitive scopes
- Writing or modifying Gmail messages

## Privacy

This MVP requests **Gmail read-only** access, parses mail on device, and does not upload mail to your own server. For a public App Store release you will need clearer disclosures and Google’s verification for sensitive scopes.
