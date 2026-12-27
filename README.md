# Grand Vault: Car Scanner

Grand Vault is a native SwiftUI iOS **car scanner**. Point the camera at
a real vehicle, hold the mint scan button for 1 second to lock, and the
scanner identifies the vehicle, estimates its base value, stacks every
bonus it earns (World First, Vice bonus, rarity, streak), and adds the
total to your garage (Daily Bounty credit included). Live rankings do
not exist yet, so the leaderboard shows only your real garage — no
seeded/sample rivals and no invented rank (1.2). Vehicles that match one of
the 176 fictional **Vice Vehicles** earn a +25% Vice bonus.

- Bundle ID: `com.abdulrahman.grandvault` · iOS 17+ · SwiftUI, no dependencies
- Sign in with Apple or as a guest; alias is generated as `Driver-` + 9 hex chars
- Scanner home: full-bleed camera/photo over the top ~72% of the
  screen, dark navy control bar below (Leaderboard / mint scan button
  with cyan-to-pink gradient ring / Garage), logo + alias/streak pill
  + share/help over the photo, Daily Bounties pill, and a glowing
  gold chamfered HUD result card with a connector dot on the photo
  (tap/swipe to collapse/expand). No tab bar — Garage, Leaderboard,
  Profile, Help and Daily Bounties slide over the scanner as sheets.
- Theme (2026-12-16, per the owner's reference screenshots): deep
  navy/black, mint primary, gold/amber secondary, cyan + pink
  accents, heavy tight numerals, HUD glows. This reverses the
  previous quiet theme for this app; branding stays ours
  (parking-bracket logo, "Grand Vault", "Vice bonus").
- Garage shows your real scan photos. The Vice Vehicles filter is the
  176-entry catalog (15 categories), locked silhouettes until found.
- Leaderboard: your real garage value/scans/models/World First
  claims and an honest "rankings not live yet" notice; share card.
- Share trophy card (1.2): ImageRenderer 1080x1350 card (scan photo
  or silhouette, make/model, value, rarity, garage total) shared
  from the result card and garage vehicle detail.
- First-scan guide (1.2): guest-first landing ("Start scanning — no
  account needed") plus framing/lighting/hold tips on the scanner
  and in the empty garage until the first real scan.
- Collection progress (1.2): rarity counts, unique models, World
  First claims and Vice catalog progress (found/176) in the garage.
- Vehicle pages show metric specs (kg, hp, Nm, 0–100 km/h, km/h, seats),
  the Vice match, and the full value breakdown.
- Fair play: the same vehicle can be added once per 90 seconds (checked
  by photo similarity, not by make/model/year/colour, so different cars
  of the same type scan back to back); screens, prints, toys and models
  do not count.

## Score mechanics (exact)

A scan's total is **base value + earned bonus rows only**, shown on
the result card in this order (headline always full commas, e.g.
`+$369,375`; rows abbreviated at/above $100K with up to two decimals
trimmed — `$202.5K`, `+$101.25K` — and full commas below $100K —
`+$50,625`, `+$15,000`):

1. **Base Value** — identification/catalog estimate.
2. **World First +50% of base** — after a real named car is
   identified (never the offline estimate with an empty make), the
   app calls
   `POST https://grand-vault-api.abdulrahman-apps.workers.dev/claim`
   with `{make, model, device_id}` (stable per-install UUID). A
   `world_first: true` answer earns the row; an unreachable/erroring
   backend means no row and never blocks the scan. Existing garage
   cars do not retro-claim. Correcting a vehicle to a different
   make/model re-claims and recomputes the breakdown; the claimed
   `make|model` key is stored on the record so the same car cannot
   claim twice for one record.
3. **Vice bonus +25% of base** — Vice catalog match.
4. **Rarity** (from base value; category `Super` is always
   Legendary): Common < $25k (no row), Rare $25k–<$60k **+$2,500**,
   Epic $60k–<$120k **+$7,500**, Legendary ≥ $120k or Super
   **+$15,000**.
5. **Streak bonus** — consecutive local-calendar days with ≥1 scan,
   stored on device. Bonus on base: 3+ days **+2%**, 7+ days **+5%**,
   14+ days **+10%** (cap). The result card banner shows
   `N-DAY STREAK!` and the next milestone (`2 more days to +2%`, or
   `Max streak bonus +10%`); the top pill flame shows the current
   streak (0 when the last scan was before yesterday).

Percentages round to whole dollars. The breakdown is stored on each
vehicle (optional fields, so older garage JSON still decodes with
its previous total). Garage total and leaderboard use final totals.

**Daily Bounties:** 3 bounties per local day, picked deterministically
from a 9-bounty pool (scan an SUV; a red car; a car worth $50K+ base;
a Vice vehicle; 2 cars today; a coupe/sports car — Coupes, Sports or
Super; a car older than 2015; a sedan; a muscle car) with a seed from
the date string, so they are the same all day and rotate daily.
Progress comes from today's stored scans. Each completed bounty
credits **+$1,000 once per day per bounty** (persisted credited
keys); credits accumulate, never expire, show as a separate
"Bounty credit" line in the garage, and are included in the garage
total and leaderboard value. Bounties reset at local midnight.

## Identification

Three engines behind one `IdentificationService` protocol, in priority
order:

1. **Scanner AI (bring your own key, optional override):** Profile →
   Scanner AI. Paste an OpenAI-compatible API key (stored in the
   Keychain only), endpoint and model, and scan photos go to that
   vision model instead of the default backend. If it errors, the app
   falls back to the offline estimate — it does not silently reroute
   to the Grand Vault backend.
2. **Grand Vault AI (default):** the scan photo (downscaled to at most
   1024px, JPEG ~0.7) is POSTed to
   `https://grand-vault-api.abdulrahman-apps.workers.dev/identify`, a
   stateless Cloudflare Worker running a Workers AI vision model. It
   returns make/model/year/trim/body category/colour/value/confidence
   and a real-vehicle check. The photo is sent for identification only
   and is not stored server-side; no alias, account or location is
   sent with it. A "not a real vehicle" verdict shows the fair-play
   rejection; other errors fall back to the offline estimate.
3. **Offline estimate (fallback):** on-device Vision classification +
   dominant colour. It only knows body style, so it returns an honest
   category-level result ("Sedan (estimate)") with a formula value —
   never a guessed make/model presented as fact.

The "Not this vehicle?" correction picker offers quick picks from the
bundled catalog first, then every make/model in the free **NHTSA vPIC**
database (no key; `GetAllMakes` / `GetModelsForMake`, cached on
device). vPIC is US-market data — broad (12k+ makes), not literally
every car; identification itself is the vision model, vPIC only
supplies names for correction. A correction that matches the bundled
catalog (including a Vice equivalent) takes its category, specs,
value and Vice bonus; otherwise the scanned category is kept, specs
are category-typical, and the value uses the formula below.

**Value formula** (only when neither the identification source nor
the bundled catalog gives a value):
`value = base[category] × 0.88 ^ age`, `age = max(0, currentYear − year)`,
minimum $800, rounded to the nearest $100. Bases (typical new price):
Sedans $28k, SUVs $38k, Sports $60k, Super $220k, Muscle $45k,
Coupes $38k, Compacts $22k, Vans $35k, Utility $42k, Off-Road $45k,
Motorcycles $14k, Emergency $60k, Service $55k, Industrial $90k,
Other $25k.

**Duplicate check:** an 8×8 average perceptual hash of the scan photo
is stored with the scan. A new scan is blocked only if a scan from
the last 90 seconds has a near-identical photo (Hamming distance
≤ 6 of 64 bits). Make/model/year/colour never block.

Scanning is camera-only (Abdulrahman's call: photo-library and demo
scans are cheating) — every scan is a real vehicle in front of the
camera. The garage starts honestly empty until the first real scan
(sample garage removed in 1.2).

## Layout

- `GrandVault/` — app sources. `ViceCatalog.swift` is generated by
  `tools/generate_vice_catalog.py` (original fictional names mapped to
  real equivalents; exact category counts).
- `previews/` — rendered preview images using the bundled photos.
- `codemagic.yaml` — manual-only simulator check + TestFlight workflows.
- `PUBLISHING.md` — release checklist and the backend-proxy requirement.
- `DESIGN_NOTES.md` — design decisions, the 2026-12-16 theme
  reversal and mechanics, and placeholders.

## Build

Open `GrandVault.xcodeproj` in Xcode 15+ and run on a device for the
camera, or use the manual Codemagic workflows (see `codemagic.yaml`).

- Year display removed 2026-12-16 (Abdulrahman's call): the AI cannot
  reliably tell the exact year from a photo, so the app shows make +
  model (+ trim) only. The year estimate stays internal (value
  formula, Codable field, backend contract unchanged) and is never
  shown; the correction picker has no year stepper, and the old
  "older than 2015" bounty was replaced with "Scan a white car".

## Accounts, ads and settings (upgrade)

- Four tabs: Scanner, Garage, Leaderboard, Settings. The
  hold-to-scan button is smaller (80pt) and sits low above the tab
  bar, centred with no Photo/Demo shortcuts (camera-only scanning).
- Accounts are optional; guest scanning is full play. Sign in with
  Apple, Google, or email in Settings (or on the landing screen) to
  back up the garage (vehicle records, alias, streak, bounty
  credit — not scan photos) to the backend and restore it on a new
  phone. Delete account and delete local data live in Settings.
  Backend endpoints and deploy steps: `backend/README.md`.
- Monetization: Appodeal banner on Garage/Leaderboard (never over
  the camera) plus one interstitial after every third dismissed
  scan result, and a one-time Remove Ads purchase
  (`com.abdulrahman.grandvault.removeads`, $2.99) with Restore.
  No subscription: a scanner has nothing recurring to sell yet.
- App identifiers live in `GrandVault/AppConfig.swift`
  (`googleIOSClientID`, `appodealAppKey`), the reversed Google
  client ID in `Info.plist`, and `GOOGLE_CLIENT_IDS` in
  `backend/wrangler.toml` — all filled with the real Grand Vault
  values.
- Honesty fixes: seeded/sample leaderboard rivals and the sample
  garage were removed (1.2); sharing is a trophy-card image or plain
  text with no referral-credit promise. Version 1.2; store listing
  (EN + AR) in `store/listing.md`.
