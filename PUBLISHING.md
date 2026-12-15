# Grand Vault — Publishing Notes

## Current state

Local project only. No GitHub repo, Codemagic app, or App Store Connect
record has been created for this scanner rebuild, and no build minutes
have been spent. `codemagic.yaml` is manual-only (no triggers) with two
workflows: `ios-simulator-check` (unsigned) and `ios-testflight` (signed).

## Scanner AI key handling — read before any public release

- The app ships **without any API key**. Identification defaults to the
  on-device Vision engine, which works offline.
- A user may paste **their own** OpenAI-compatible key in
  Profile → Scanner AI. It is stored only in the iOS Keychain
  (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), never in code,
  UserDefaults, the repo, or logs. Scan photos go only to the endpoint
  the user configured, billed to their account.
- **For a public launch with built-in AI identification, a backend proxy
  is required.** Never ship a developer key inside the app binary — it
  will be extracted and abused. The proxy should hold the key server-side,
  authenticate the app/user, rate-limit per driver, and forward the photo
  to the vision provider. `AIIdentificationService` already speaks a
  simple JSON-over-HTTPS shape, so pointing `endpoint` at the proxy is a
  small change; the proxy must return the same chat-completions envelope
  or the parser must be adapted.
- App Store review: disclose in the privacy policy and App Privacy
  answers that photos are sent to a third-party AI service when the user
  enables Scanner AI (and, with a proxy, for every scan). The in-app
  privacy text already covers the bring-your-own-key case; update it if
  the proxy ships.

## Placeholders that need a backend before public launch

- **Leaderboard Top 50** is seeded locally (deterministic
  `Driver-XXXXXXXXX` rivals, $31.4M → $52k). Real rankings need accounts
  and a server; the user is inserted at their true rank among the seeds.
- **Referral $1,000** is simulated: the link/copy/share UI works, but no
  credit is granted until a backend can verify a referred driver's first
  scan.
- **Garage sync** does not exist: garage, photos and alias live on the
  device (JSON in UserDefaults + photos in Documents/ScanPhotos).
  Sign in with Apple currently only links the provider locally.
- **Vehicle values/specs** are estimates from the bundled catalog
  (generated ranges per category), not live market data.

## Release sequence (when approved)

1. Create the private GitHub repo and push this project.
2. Apple Developer: register App ID `com.abdulrahman.grandvault` with the
   Sign in with Apple capability **before** creating the provisioning
   profile, or signed builds fail entitlement validation.
3. App Store Connect: create the app record; note the numeric Apple ID.
4. Codemagic: connect the repo, add the App Store Connect API key
   integration named `codemagic`, an `app_store` variable group with
   `APPLE_ID`, the distribution certificate, and the App Store profile
   named `grandvault_app_store` (see comments in `codemagic.yaml`).
5. Run `ios-simulator-check` first; fix any compile errors; then run
   `ios-testflight` for an internal build and playtest on device
   (camera hold flow, permission denial, demo scan, correction picker).
6. Before App Store submission: hosted privacy/terms URLs (in-app text
   exists), screenshots from a real build, App Privacy answers matching
   the Scanner AI behaviour above, and a decision on the backend proxy.

## Privacy summary

No ads, no in-app purchases, no tracking, no location. Camera and photo
library are used only to scan. Scan photos stay on device unless the
user enables Scanner AI with their own key.
