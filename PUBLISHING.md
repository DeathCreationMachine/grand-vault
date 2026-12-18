# Grand Vault — Publishing Notes

## Current state

Local project only. No GitHub repo, Codemagic app, or App Store Connect
record has been created for this scanner rebuild, and no build minutes
have been spent. `codemagic.yaml` is manual-only (no triggers) with two
workflows: `ios-simulator-check` (unsigned) and `ios-testflight` (signed).

## Identification backend and Scanner AI key handling

- **Default identification is the Grand Vault AI backend:**
  `POST https://grand-vault-api.abdulrahman-apps.workers.dev/identify`
  (Cloudflare Worker + Workers AI vision model, source in `backend/`).
  The app sends only the scan photo (≤1024px JPEG) as
  `{"image_base64": ...}` — no alias, account or location. The Worker
  is stateless by design: the photo is processed for identification
  and not stored server-side. The backend must be deployed and
  healthy before a TestFlight build is useful; if it is unreachable
  the app falls back to the honest offline body-style estimate.
- The app ships **without any API key**. A user may paste **their
  own** OpenAI-compatible key in Profile → Scanner AI as an override;
  it is stored only in the iOS Keychain
  (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), never in code,
  UserDefaults, the repo, or logs. With a key saved, photos go to the
  user's endpoint instead of the backend; errors fall back to the
  offline estimate, never silently to the backend.
- Never ship a developer key inside the app binary — it will be
  extracted and abused. That is exactly what the backend avoids: the
  Workers AI binding lives server-side. Keep rate limiting on the
  Worker (the app handles HTTP 429 by falling back offline).
- The correction picker uses the free **NHTSA vPIC** database
  (US-market makes/models, no key, cached on device). No photo or
  personal data is sent to NHTSA.
- App Store review / App Privacy: scan photos are transmitted off
  device for identification, so the privacy manifest declares
  Photos or Videos, not linked to identity, not tracking, purpose
  App Functionality. The in-app privacy text, camera/photo usage
  strings and this file describe the backend, the bring-your-own-key
  override and the offline fallback. Hosted privacy/terms URLs must
  match before submission.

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
- **Vehicle values/specs** are estimates: backend/catalog values when
  available, otherwise the documented category formula and
  category-typical specs. Not live market data.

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
   exists), screenshots from a real build, and App Privacy answers
   matching the identification behaviour above.

## Privacy summary

No ads, no in-app purchases, no tracking, no location. Camera and photo
library are used only to scan. Scan photos are stored on device and a
copy is sent for identification only — to Grand Vault AI by default
(not stored server-side), or to the user's own Scanner AI endpoint if
they saved a key. Offline, identification is an on-device body-style
estimate and nothing is sent.

## Status (2026-12-15)
- Private repo: github.com/lolfallahlol-arch/grand-vault (39 files, main)
- Codemagic app grand-vault (id 6b2137143a4eedc80bb01cf4), manual-only workflows.
  Simulator compile-check build #1 SUCCEEDED (1m21s). Signed ios-testflight
  build uploaded 1.0 (1); Codemagic post-processing flagged missing Beta App
  test info (external testing only) — internal distribution succeeded.
- App Store Connect: "Grand Vault: Street Scanner" (plain "Grand Vault" taken),
  Apple ID 6847608400, SKU grandvault, internal group "Internal Manual".
  Build 1.0 (1) Testing for internal testers, expires in 90 days.
- Signing: profile "Grand Vault App Store" (Codemagic ref grandvault_app_store),
  cert cube_sprinkle_distribution (expires 2027-12-14), env group app_store
  with APPLE_ID=6847608400, ASC integration "codemagic".
- External beta still needs Beta App test information (feedback email +
  review contact incl. phone) — not filled in.

## Status (2026-12-16) — scanning fix, not yet built

Playtest of build 1.0 (1) found two bugs: a different car was refused
as "already scanned", and the identified car was wrong. Root cause:
the on-device engine returned the first catalog entry in the detected
body category, and the duplicate check keyed on make+model+year+
colour. Fixes in code (awaiting coordinator push + manual Codemagic
run; no build minutes spent by this change):

- Default identification is now the Grand Vault AI backend above
  (Workers AI vision), with the user's own key as override and an
  honest offline body-style estimate as fallback.
- Correction picker searches all makes/models in NHTSA vPIC.
- Duplicate check is photo-similarity only (perceptual hash, 90s).
- `codemagic.yaml` no longer sets `submit_to_testflight: true` — that
  submits for external beta review, which needs Beta App test info.
  Internal distribution only: `beta_groups: [Internal Manual]` assigns
  the internal group directly; if a build ever lands unassigned, add
  it to the group manually in App Store Connect. (The identical
  `submit_to_testflight: true` + internal group setup uploaded fine
  for One Country Left 1.0 (2) and Grand Vault 1.0 (1), but flagged
  missing Beta App test info in post-processing.)

## Status (2026-12-16) — reference-UI rework, not yet built

Per the owner's reference screenshots ("make it like this in the UI
and UX and themes also the technical"), the app was reworked to the
mint/gold/cyan/pink HUD design — full-bleed photo scanner, glowing
chamfered result card with breakdown rows, streak pill/banner,
Daily Bounties — reversing the previous quiet theme for this app.
Branding stays ours (Grand Vault, parking-bracket logo, "Vice
bonus"); no reference name/logo/art is used. Awaiting coordinator
push + manual Codemagic run; no build minutes spent by this change.

Mechanics now real (exact numbers in README "Score mechanics"):
World First (+50%) via `POST /claim {make, model, device_id}` on the
existing backend host — the endpoint is being built in parallel to
that fixed contract; until it answers, scans simply earn no World
First row. Streaks and Daily Bounties (+$1,000 credit per completed
bounty, once per day per bounty) are on-device and real. Still
placeholders: seeded Top 50 leaderboard, simulated referral credit,
local-only persistence, AI/catalog value estimates.

Privacy delta: the claim sends make, model and a random per-install
device identifier (no photo/alias/location). In-app privacy/terms
text was updated to disclose this; hosted privacy/terms URLs must
match before submission, and App Privacy answers should be rechecked
for the device identifier.

- 2026-12-16: year removed from all user-facing display (result card,
  garage, detail, correction picker, help copy) per Abdulrahman —
  exact year is not reliably identifiable from a photo. Internal
  year estimate retained for valuation only; backend unchanged.

## Upgrade checklist (accounts / ads / Remove Ads)

Before the next TestFlight build:
1. Done: `googleIOSClientID` + `appodealAppKey` in
   `GrandVault/AppConfig.swift`, reversed Google client ID in
   `Info.plist`, `GOOGLE_CLIENT_IDS` in `backend/wrangler.toml`.
2. Create the non-consumable `com.abdulrahman.grandvault.removeads`
   ($2.99) in App Store Connect with a review screenshot.
3. Deploy the backend accounts/sync update (see
   `backend/README.md`): apply `migrations/0002_accounts_sync.sql`
   with `wrangler d1 execute --remote --file=...`, set
   `GOOGLE_CLIENT_IDS`, `wrangler deploy`, smoke-test `/auth/me`.
4. Privacy labels now include account email/name/user ID (linked,
   app functionality), photos (not linked), and Appodeal ads data
   (device ID / advertising data / product interaction, tracking).
   `PrivacyInfo.xcprivacy` matches; update App Store Connect labels
   to match before submission.
5. Still placeholder: preview leaderboard with sample rivals
   (labelled in-app), no referral program, scan photos do not sync.
