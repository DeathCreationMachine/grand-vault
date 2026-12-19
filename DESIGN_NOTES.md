# Grand Vault — Design Notes

## Reference rework (2026-12-16) — current direction

The owner supplied reference screenshots of the scanner result screen
(expanded and collapsed) and asked for the UI, UX, theme and
technical mechanics to match. This **reverses the previous quiet
"unslop" theme for this app** (kept below as history). Branding stays
ours throughout: app name "Grand Vault", parking-bracket logo mark +
wordmark, bonus row labelled "Vice bonus"; no reference name, logo
or artwork anywhere.

### Theme

Deep navy/black (`#040B16` bg, `#030912` control bar, `#071222` HUD
card), mint `#5FF2B6` primary, gold `#F6B63E` secondary, cyan
`#4DDBF2` + pink `#F58AC4` accents, flame orange for streaks.
Heavy SF Rounded display numerals/headlines with tight tracking,
bold UI text. Glows on the result-card border and centre button;
chamfered-corner HUD cards (result, vehicle-detail breakdown) with a
stepped top notch; cyan-to-pink gradient ring on the centre scan
button and logo tile edge. Tokens live in `Theme.swift` (legacy
token names kept, so every screen re-themed together).

### Scanner layout

Full-bleed camera/photo over the top ~72% of the screen (no band or
card), navy control bar below. Over the photo: logo + wordmark
top-left; dark alias pill (`Driver-XXXX` + divider + flame + streak
count); circular share/download + help buttons top-right; "Daily
Bounties" pill (target icon, divider, cyan `n/3`, chevron) opening
the bounties sheet. Result: cyan ring dot on the photo (~62% x) with
a connector line down to the card. Expanded card: green check +
"Added to garage" in mint, car name large bold white, huge mint
`+$369,375`-style headline, divider, breakdown rows with small icons
(car / gold trophy / pink gamepad / pale-gold diamond / orange
flame), brown/amber streak banner (`N-DAY STREAK!`, next milestone),
"Not this vehicle?" link, close affordance. Collapsed: compact dark
rounded card, check + name + large grey-mint total, connector still
shown. Tap/swipe toggles expand/collapse; tapping the centre button
dismisses (holding it starts the next scan). Bottom bar: gold trophy
Leaderboard circle left, huge mint centre circle with gradient ring
(scan brackets, dark check on success) and the hold/identify
percentage under it, Garage circle right, labels under the sides,
Photo/Demo scan links below. Garage, leaderboard, detail, profile,
landing/sign-in, help, correction picker and the new bounties sheet
all carry the same theme.

### Mechanics (real)

Exact numbers are documented in README "Score mechanics" and in
`Models.swift` (`ScoreEngine`, `Bounty`): total = base + earned rows
only (World First +50% via backend `POST /claim`, Vice bonus +25%,
rarity +$2,500/+$7,500/+$15,000, streak +2%/+5%/+10% at 3/7/14
days); Daily Bounties are 3 deterministic per local date from a
9-bounty pool, +$1,000 credit each once per day per bounty,
accumulated into the garage total/leaderboard with a separate
"Bounty credit" line. Breakdown fields on `ScannedVehicle` are
optional, so pre-rework garage JSON decodes with its old total.

### Placeholders (unchanged)

Seeded Top 50 leaderboard and simulated referral credit are still
placeholders; World First, streaks and bounties are real (World
First depends on the `/claim` endpoint being deployed — until then
it simply earns no row). Values/specs remain AI/catalog estimates.

### Unslop within this identity (2026-12-16, build 1.0 (5))

Craft pass following **unslop** by Damir Sokolovsky
([@heydamir](https://x.com/heydamir)), CC BY 4.0 —
https://github.com/heydamir/unslop — applied *inside* the reference
identity above, not against it: the full-bleed camera, navy/mint/
gold/cyan/pink HUD, breakdown card, streak and bounties stay, since
the owner asked for that look and approved it on device. Direction:
product = scan real cars, grow a garage, rank by value; character =
arcade, nocturnal, competitive; world = neon street at night;
moments = the car photo and the result card; signature = parking-bay
brackets + connector dot. What the pass fixed is the chrome around
those moments:

- **Spacing:** 4pt rhythm (garage card spacing 7→8, padding 10→12,
  breakdown rows 7/10→8/12, streak banner 14/10→12/16/12, filter
  pills 18/42→16/40, primary/secondary buttons 54→52, bounty row
  42→44); equal things equal sizes (garage cards stretch to row
  height, two-line title reserve).
- **Colour/glow:** glows now belong to the moments only (result-card
  gold border, centre button, connector). Chrome glows removed
  (logo tile, selected filter) or halved (primary button, leaderboard
  trophy/own card, profile avatar, detail total, side buttons,
  bounties-complete, streak flame); Vice preview shadow is neutral
  black; hairlines quieter (cyan 22%→16%).
- **Type:** UI text default weight semibold→medium so bold/heavy
  actually mean emphasis (headlines/numbers stay heavy rounded);
  money format consistent (`$812K`, not `$812k`).
- **Details/touch:** collapsed card radius 22→20 (radius by size);
  close buttons 36→40pt, result-card X/chevron hit areas 26/28→36pt
  with the same visuals.
- **Motion:** result-card spring damping 0.82→0.92 (less bounce),
  one ease-out curve elsewhere, press scale 0.97.
- **Layout bugs found on device (same build):** garage photos used a
  bare `scaledToFill` image that overflowed its frame, covering card
  text and the next grid row — `VehiclePhotoView` now uses the
  bounded-overlay pattern and garage photos sit in a fixed 4:3 box
  inside card padding; result-card header restructured so "Added to
  garage" is one line on its own row (X at its far right) and the
  car name + total share the next baseline without wrapping.

---

## History: clean-room scanner + unslop pass (superseded 2026-12-16)

## Unslop pass (v3)

Design craft pass following **unslop** by Damir Sokolovsky
([@heydamir](https://x.com/heydamir)), CC BY 4.0 —
https://github.com/heydamir/unslop. Features, screens, content and
order are unchanged from v2; only spacing, colour, icons, copy, type,
layout, details, visuals and motion changed, in that pass order. Web
tokens were adapted to SwiftUI points and centralised in `Theme.swift`.

### Direction

- **Product:** Scan a real car, learn what it is and what it's worth,
  keep it in your garage, rank by garage value.
- **Character:** Precise, nocturnal, matter-of-fact.
- **World:** A parking structure at night — asphalt, painted bay
  lines, instrument cluster, VIN plate.
- **Moments:** (1) The live camera viewport / car photo. (2) The scan
  result and vehicle detail photo with its value figure. Colour lives
  there, not in the chrome.
- **Signature:** Parking-bay corner brackets, used only in the scanner
  viewport and as the flat logo glyph; mono type for plate-like data
  (alias, values, counts, stats).

### Audit (v2 slop found, all fixed)

- Cyan→purple→pink gradients on the logo tile, scan button, Vice
  bonus pills, VICE tags, scan line, found silhouettes and the landing
  hatchback outline; gradient text on the wordmark subtitle.
- Coloured glows/shadows on the scan button, logo tile, brackets,
  result connector dot and landing car.
- Neon cyan/pink viewport brackets and cyan-tinted borders/tags.
- Lavender leaderboard rows, parallelogram rank badges, black top-3
  rows with white racing stripes, filled medal circles.
- Gold trophy icons and gold DEMO labels; sparkles icon for Scanner AI.
- Uppercase tracked "STREET SCANNER", "SEDANS", "VICE", "DEMO SCAN"
  and uppercase form labels.
- Heavy/bold weights (700–900) on nearly every heading, label and
  figure; many lavender/slate text tints instead of three text roles.
- Everything a pill: CTAs, filters, tags, status, alias, category menu.
- Spacing off the 4pt grid (14/18/22/26/30/34/38/42/46/54…), uneven
  row heights and gaps, values not in one aligned mono column.
- Copy: warning glyphs in alert titles, trailing periods on labels,
  "Sign In" / "Continue as Guest" title case, em-dash hype phrasing.
- Motion: bouncy spring on the result card, 0.95 press scale, move-in
  transition; segmented identifying bar in cyan.

### Per-pass changes

1. **Spacing** — 4pt grid everywhere; page padding 20, card padding
   16, grid gaps 16/20, leaderboard rows a uniform 52 with hairline
   separators, rank/value/stat columns aligned.
2. **Colour** — one ink neutral ramp (`#0B0D14` bg, `#11141C` card,
   `#1A1E28` raised, white 8% hairlines, text `#EEF0F5` / `#A3A9B8` /
   `#7A8296`). One accent: streetlight amber `#F0A832` (~8.6:1 on the
   background; dark text on amber ~8.4:1), used only for the logo
   glyph, locked brackets, hold progress, bonus figures, own rank and
   the #1 numeral. Cyan/pink/purple/lavender removed from chrome
   entirely. Semantic green/red toned down for success/error only.
   Medals are rank numerals in amber/silver/bronze text, never filled
   badges or stripes. Depth is surface steps + hairlines, no shadows.
3. **Icons** — SF Symbols at 17pt regular in secondary colour
   (chevrons/locks/close 13pt); trophy and house no longer filled or
   gold; sparkles replaced with a key for Scanner AI.
4. **Copy** — plain and sentence case ("Street scanner", "Sign in",
   "Continue as guest", "Privacy policy"); no exclamation marks, no
   warning glyphs, no trailing periods on labels/buttons, no hype.
   Landing headline says what it does: "Scan a car. Know what it is,
   and what it is worth."
5. **Type** — SF Pro regular/medium only (medium is the emphasis),
   SF Mono for alias, values, counts and stats. Sentence case
   everywhere, no tracking, tabular figures, one money format
   (`$48,210`; abbreviated `$31.4M` only in leaderboard rows).
6. **Layout** — landing is the bundled hero photo as a scene with the
   headline left-aligned on calm space below it, one primary and one
   quiet secondary ("How it works") action; silhouette band and
   gradient badge deleted. Screen order and content unchanged.
7. **Details** — radius by size: controls 12, cards 16, sheets 20,
   nested math (status label 10 inside the 20-radius viewport). Pills
   only where truly pill-shaped (the 4pt identifying bar). Filter
   selection is a raised surface step; the Vice bonus is quiet amber
   mono text, not a pill. Logo is a flat dark tile with hairline
   border and amber bay-bracket glyph; app icon regenerated flat to
   match, no gradient or glow. Scan button is an off-white circle with
   a dark bracket glyph and an amber progress ring while holding;
   viewport brackets are off-white and turn amber on lock.
8. **Visuals** — no decorative filler. The car photos carry the
   colour: landing hero, scanner viewport, garage cards, detail
   photo. Locked Vice entries are muted-grey silhouettes with a small
   muted lock; found entries are primary-colour silhouettes on the
   raised surface (no pale-lavender panel, no gradient fill).
9. **Motion** — one ease-out curve (`cubic-bezier(0.22, 1, 0.36, 1)`),
   150–320ms, press scale 0.98, no pulse/bounce/glow loops. The
   identifying progress is a thin amber bar with a mono percentage.

Template check: with the name swapped out it should still read as a
night parking-structure instrument — bay brackets, mono plate data and
streetlight amber, restrained and consistent.

## Screens

Landing (flat logo, hero photo, left-aligned headline, Sign in /
How it works) → sign-in dialog (Apple / guest, alias `Driver-` + 9
hex) → scanner home (top bar, camera viewport band with off-white
bay brackets and quiet status label, leaderboard / off-white scan
button / garage row) → hold 1s to lock (brackets tighten and turn
amber, thin amber scan line, progress ring, haptics) → identifying
bar → result card top-left with connector line, category, mono value,
amber bonus text, correction picker. Garage sheet (All photo cards /
Vice Vehicles 176 catalog with category jump menu and sticky headers,
preview overlay), Leaderboard sheet (own status, referral card, quiet
Top 50 list, driver garages), vehicle detail (mono metric spec rows,
Vice row, value, delete), Profile (provider, mono alias, refer,
share, Scanner AI, sign out), Help (4 steps + fair play),
privacy/terms sheets, camera-unavailable and fair-play rejection
alerts.

## Decisions and discrepancies

- **Hold duration 1s vs 5s:** the reference Help says hold 1 second to
  lock, while its garage empty state says 5 seconds. We use **1 second**
  (the Help copy is the more deliberate instruction) everywhere,
  including our empty-state copy.
- **Vice bonus +25%:** the reference marketing mentions a larger
  multiplier in places, but its garage actually shows +25%. We use +25%
  consistently.
- **Vice catalog:** 176 original fictional brand+model names generated
  into `ViceCatalog.swift` by `tools/generate_vice_catalog.py`, mapped to
  real equivalents across the 15 categories with the exact counts
  (Coupes 25, Muscle 22, Sports 20, Super 18, SUVs 16, Sedans 14,
  Compacts 12, Motorcycles 11, Off-Road 10, Vans 9, Utility 7,
  Emergency 5, Service 4, Industrial 2, Other 1 — the Other entry is a
  light aircraft and Utility includes a boat, since any vehicle counts).
  Specs/values are plausible generated estimates per category, not
  researched figures for each model.
- **Photos, never cartoon cars:** garage cards use the user's real scan
  photo. Bundled photos (hero sports coupe, demo SUV, demo sedan) power
  the demo scan and the labelled sample garage. Vice catalog cards use
  flat category silhouettes (muted grey + lock when locked, primary
  colour on raised surface when found).
- **Identification honesty:** on-device Vision cannot reliably name exact
  make/model, so the offline fallback is presented as a body-style
  estimate ("Sedan (estimate)") with a searchable correction picker —
  never a guessed car. Real identification comes from the Grand Vault
  AI backend by default (Workers AI vision; photo sent for
  identification only, not stored server-side), or the user's own
  Scanner AI key when saved. The correction picker searches the free
  NHTSA vPIC make/model database beyond the bundled quick picks.
  The 90-second fair-play check compares photo similarity only, so
  different cars of the same type are never refused as duplicates.
  See PUBLISHING.md.

## Placeholders

Seeded Top 50 leaderboard, simulated referral credit, local-only
persistence, generated catalog specs/values, offline identification
is body-style only. No monetization, ads, feed, map, friends, chat or
history.

- 2026-12-16: titles are make + model (+ trim), no year anywhere
  user-facing (Abdulrahman's call; AI year guesses undermined trust).

## Settings tab + smaller scan button (upgrade)

Unslop within the approved navy/mint/gold HUD identity: four tabs
(Scanner/Garage/Leaderboard/Settings), 80pt hold-to-scan button low
above the tab bar, settings as calm
cards (profile stats, account, Remove Ads, Scanner AI, preferences,
about, data) with one mint primary action per card, sentence case,
no new glows. Preview leaderboard and sample states are
labelled in-app instead of presented as real.

- Photo and Demo scanner buttons removed (Abdulrahman's call: they
  are cheating). Scanning is camera-only; the hold-to-scan button
  sits centred alone in the control bar. The labelled sample
  garage remains as a preview.
