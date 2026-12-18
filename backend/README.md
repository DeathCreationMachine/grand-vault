# Grand Vault — backend

Real car identification for the iOS scanner: a Cloudflare Worker calling a
free Workers AI vision model, plus a D1-backed "World First" claim registry
(the first person ever to scan a given make+model), optional accounts
(Apple / Google / email — same contract as the One Country Left backend, so
the iOS AuthManager is shared) and garage backup/sync. No user API key, no
app secret, no paid service, nothing embedded in the app. Guest scanning
needs no account. This replaces the on-device guesser that returned the
first catalog entry per body category.

## Architecture

```
iOS app ──HTTPS/JSON (base64 JPEG)──▶ Worker (src/index.js)
                                          ├─ env.AI.run ─▶ Workers AI vision model
                                          └─ env.DB ─────▶ D1 "grand-vault"
                                                (claims, users, sessions,
                                                 user_devices, garage_backups)
```

- **Model:** `@cf/meta/llama-3.2-11b-vision-instruct` — free-tier vision
  model on Workers AI, good enough at make/model/year from a photo and
  follows strict-JSON prompts. Meta models need a one-time license
  agreement per account: already agreed for this account
  (the Worker also auto-agrees and retries once if it ever hits the
  model-agreement error 5016 again).
- **Prompt:** identify the vehicle, return ONLY strict JSON;
  `is_real_vehicle=false` for screens/toys/scale models/prints/no vehicle;
  best-guess make/model/year even when uncertain, with honest confidence;
  value = typical used USD market value.
- **Server-side sanitation:** the reply is parsed robustly (code fences /
  prose stripped), then every field is validated/clamped — year
  1950–next model year (out-of-range → null), value $300–$5,000,000, confidence 0–1,
  strings trimmed and length-capped, `body_category` mapped onto the app's
  fixed list (below), unknown → `Other`. A "real vehicle" reply with no
  make and no model is treated as an AI failure (502), not an answer.
- **Photos are not stored.** The image goes to Workers AI for the one
  inference call and is gone. State kept: the rate-limit counters (hashed
  IP + UTC date, in the Cache API) and the World First claim registry in
  D1 (normalized make+model, hashed device id, claim timestamp — no
  photos). Optional accounts and garage backups also live in D1 (below).

## API

Base URL: `https://grand-vault-api.abdulrahman-apps.workers.dev`
CORS is permissive (`*`); `/identify` and `/claim` need no auth header (the
rate limit is the guard), account/sync routes use
`Authorization: Bearer <session token>`.

| Route | Body | Returns |
|---|---|---|
| `GET /health` | — | `{ok:true, service:"grand-vault-api", ai_model:"<model id>"}` |
| `POST /identify` | `{"image_base64":"<base64 JPEG>"}` (app downscales to ≤1024px, quality ~0.7) or a raw `image/jpeg` body | identification (below) |
| `POST /claim` | `{"make":"Toyota","model":"RAV4","device_id":"<id>"}` | `{world_first, make, model}` (below) |
| `POST /auth/email/register` | `{"email","password","device","displayName"?}` | `{ok, token, expiresAt, user}` |
| `POST /auth/email/login` | `{"email","password","device"}` | `{ok, token, expiresAt, user}` |
| `POST /auth/apple` | `{"identityToken","device","displayName"?}` | `{ok, token, expiresAt, user}` |
| `POST /auth/google` | `{"idToken","device","displayName"?}` | `{ok, token, expiresAt, user}` |
| `POST /auth/logout` | Bearer | `{ok:true}` |
| `POST /auth/link-device` | Bearer + `{"device"}` | `{ok, user}` |
| `GET /auth/me` | Bearer | `{ok, user}` |
| `DELETE /auth/me` | Bearer | `{ok:true, deleted:true}` (aliases: `DELETE /auth/account`, `POST /auth/delete`) |
| `PUT /sync/garage` | Bearer + `{"garage":<JSON>,"alias"?,"garage_value","scan_count"}` | `{ok, alias, garage_value, scan_count, updatedAt, …}` |
| `GET /sync/garage` | Bearer | `{ok, garage, alias, garage_value, scan_count, updatedAt, …}` |

`POST /identify` 200 response — note `model` is the **vehicle** model and
`ai_model` is the Workers AI model id:

```json
{
  "is_real_vehicle": true,
  "make": "Toyota",
  "model": "RAV4",
  "year_estimate": 2021,
  "year_range": [2019, 2023],
  "trim": "XLE",
  "body_category": "SUVs",
  "color": "silver",
  "value_usd_estimate": 26500,
  "confidence": 0.82,
  "source": "workers-ai",
  "ai_model": "@cf/meta/llama-3.2-11b-vision-instruct"
}
```

- `year_estimate` / `year_range` / `value_usd_estimate` are `null` when the
  model can't estimate (value is always null when `is_real_vehicle` is
  false). If the model gives a year but no range, the server synthesizes
  ±2 years.
- `body_category` is always one of the app categories: Coupes, Muscle,
  Sports, Super, SUVs, Sedans, Compacts, Motorcycles, Off-Road, Vans,
  Utility, Emergency, Service, Industrial, Other. Synonyms are mapped
  server-side (crossover→SUVs, pickup→Utility, police→Emergency,
  hatchback→Compacts, supercar→Super, …); role beats body shape.
- JPEG/PNG/WebP/GIF are accepted (sniffed by magic bytes, not trusted from
  the content type). A `data:` URI prefix on `image_base64` is tolerated.

`POST /claim` — "World First" registry. The first claim ever of a
normalized make+model returns `world_first: true`; every later claim of
the same make+model returns `false`, including the same device
re-claiming. It is true exactly once per make+model, globally.

```json
// request
{"make": "Toyota", "model": "RAV4", "device_id": "3F2A…-device-uuid"}
// 200 response (make/model echoed normalized)
{"world_first": true, "make": "toyota", "model": "rav4"}
```

- **Normalization:** lowercase, trim, collapse whitespace, punctuation
  treated as a separator — `Mercedes-Benz` == `mercedes benz`,
  `F-150` == `f 150`, `Land   Cruiser` == `land cruiser`. The registry key
  is `<normalized make>|<normalized model>`.
- **Storage:** D1 database `grand-vault`
  (`979b36ce-2faf-4f21-b32c-6d7aa9b32cfa`), table
  `claims(make_model TEXT PRIMARY KEY, device_id TEXT, claimed_at TEXT)`
  (the `device_id` column holds a SHA-256 hash of the id, never the raw id;
  rows claimed before that change still hold the raw id and nothing reads
  the column)
  (schema: `migrations/claims.sql`), bound as `DB`. The claim is one
  atomic `INSERT OR IGNORE`; `world_first` is whether that insert actually
  inserted (`meta.changes == 1`), so concurrent first claims can't both win.
- **Validation:** `make`/`model` non-empty strings ≤80 chars (and
  non-empty after normalization), `device_id` non-empty string ≤128 chars,
  body ≤4 KB. No photo involved.
- **Rate limit:** ~60 claims/day/IP (`CLAIM_RATE_LIMIT_PER_DAY`), separate
  counter from `/identify`, same Cache API pattern.

### Accounts + garage sync

Same contract as the One Country Left backend. `displayName` carries the
Grand Vault alias (an `alias` field is accepted everywhere `displayName`
is). `device` is the app's device UUID; signing in links it to the account
(`linkedDevices` counts linked devices, stored as hashes only).

```json
// sign-in success (register / login / apple / google)
{"ok": true, "token": "<bearer token>", "expiresAt": "<ISO timestamp>",
 "user": {"id": "<uuid>", "email": "spotter@example.com",
          "displayName": "Vault Hunter", "providers": ["email"],
          "linkedDevices": 1, "createdAt": "<ISO timestamp>"}}
```

- **Email:** password 8–200 chars, stored as PBKDF2-HMAC-SHA256 (100k
  iterations, per-user salt). Login runs PBKDF2 even for unknown emails,
  so unknown-email and wrong-password cost the same and return the same
  `invalid_credentials`.
- **Apple:** identity token verified against Apple JWKS (RS256), issuer
  `https://appleid.apple.com`, audience `com.abdulrahman.grandvault`
  (bundle id), expiry checked.
- **Google:** ID token verified against Google JWKS, audiences from the
  `GOOGLE_CLIENT_IDS` var (comma-separated; `GOOGLE_CLIENT_ID` singular
  also accepted). Configured with the Grand Vault iOS client ID in
  `wrangler.toml`; an empty var would return
  `503 google_not_configured`.
- **Provider linking:** a provider sign-in whose verified email matches an
  existing account attaches to that account (`providers` grows) instead of
  creating a duplicate. Unverified emails never link.
- **Sessions:** random 256-bit bearer tokens, only the SHA-256 hash stored,
  ~90-day expiry. Logout deletes the session. `DELETE /auth/me` removes
  the user, all sessions, device links and the garage backup (World First
  claims are a global registry and are not rewritten); the email is then
  free to register again.
- **Garage sync:** one backup per user. `PUT /sync/garage` stores the
  `garage` JSON exactly as sent (object or array, body ≤2 MB) plus
  `garage_value` / `scan_count` (camelCase `garageValue` / `scanCount`
  accepted; both validated, `scan_count` defaults to the array length when
  `garage` is an array). A sent `alias` also becomes the account's
  `displayName`. `GET /sync/garage` returns the blob and metadata in both
  snake_case and camelCase; with no backup yet it returns `garage: null`
  (not an error). Last write wins — there is no merge/conflict handling.
- **Schema:** `migrations/0002_accounts_sync.sql` (`users`, `sessions`,
  `user_devices`, `garage_backups`; `claims` untouched). The Worker also
  creates these tables lazily, so deploying code before the migration is
  safe.

Errors are `{"error":"<code>"}`:

| Status | Code | When |
|---|---|---|
| 400 | `bad_input` | identify: not JSON / missing or invalid base64 / not an image. claim: not JSON / missing, empty, non-string or over-length make/model/device_id |
| 404 | `not_found` | unknown route |
| 405 | `method_not_allowed` | wrong method on a known route |
| 400 | `invalid_email_or_password` | register: bad email, or password outside 8–200 chars |
| 400 | `invalid_json` / `bad_input` | auth/sync: body not a JSON object; sync: missing/non-object `garage` or bad `garage_value`/`scan_count` |
| 401 | `invalid_credentials` | login: unknown email or wrong password (same error on purpose) |
| 401 | `invalid_apple_token` / `invalid_google_token` | provider token failed verification |
| 401 | `unauthorized` | missing, unknown or expired bearer token |
| 409 | `email_already_registered` | register with an email that already has an account |
| 413 | `payload_too_large` | identify/garage body over 2 MB; claim body over 4 KB; auth body over 16 KB |
| 429 | `rate_limited` | over ~30 identifies, ~60 claims, ~60 credential attempts or ~300 garage uploads per day from this IP |
| 500 | `internal` | unexpected server error (details logged server-side only) |
| 502 | `ai_failure` | Workers AI error or unparseable/empty identification |
| 503 | `claim_unavailable` / `auth_unavailable` | D1 unreachable / binding missing |
| 503 | `google_not_configured` | `GOOGLE_CLIENT_IDS` not filled in yet |

## Rate limit & abuse (v1)

- **~30 identifies/day/IP** (`RATE_LIMIT_PER_DAY` var), counted in the
  Cache API keyed by SHA-256(IP) + UTC date, expiring at UTC midnight.
  Approximate by design: cache is per-datacenter and increments race, so
  treat it as a speed bump, not a hard quota.
- **~60 claims/day/IP** (`CLAIM_RATE_LIMIT_PER_DAY` var), its own counter
  bucket, same approximate Cache API pattern. The atomic primary-key
  insert is the real guard: a claim can only ever be won once.
- **~60 credential attempts/day/IP** (`AUTH_RATE_LIMIT_PER_DAY` var) for
  register/login/Apple/Google/account-delete, and **~300 garage
  uploads/day/IP** (`SYNC_RATE_LIMIT_PER_DAY`), each its own bucket, same
  approximate Cache API pattern. Only `cf-connecting-ip` is trusted for
  the bucket key (client-sent forwarding headers are ignored, so they
  can't mint fresh buckets).
- **Payload caps** (streamed with a hard cap, so chunked bodies without a
  content-length are also bounded): 2 MB for `/identify` and
  `/sync/garage`, 4 KB for `/claim`, 16 KB for auth bodies.
- No app secret: anyone who finds the URL can spend the free AI allocation
  at 30/day/IP. **v2 hardening** before a big push: Apple App Attest to
  prove requests come from the real app, and/or Cloudflare rate-limiting
  rules. Same note as the One Country Left backend.

## Free-tier limits

Verified against Cloudflare's Workers AI pricing:

- **Workers AI free allocation: 10,000 Neurons/day**, on both Workers Free
  and Paid, resetting 00:00 UTC. On Workers Free there is no paid overage —
  past the allocation, AI calls fail (the app sees 502) until the reset.
- This model costs **4,410 Neurons per 1M input tokens** and **61,493 per
  1M output tokens**. One identify is roughly ~1–2k input tokens (prompt +
  image) and ~150 output tokens, i.e. on the order of **~15–25 Neurons**,
  so the free allocation covers roughly **400–600 identifies/day** across
  all users. (Estimate from the per-token rates; actual image token count
  varies with image size — downscaling in the app helps.)
- Workers Free also allows 100k requests/day, far above what the AI
  allocation permits, so Neurons are what runs out first. The step up is
  Workers Paid ($5/mo, then $0.011 per 1,000 Neurons) — not needed at
  launch, and nothing here requires it.

## Tests

```sh
npm test   # 19 tests, no Cloudflare account needed
```

`env.AI` is stubbed and the Cache API counter is faked.
`test/worker.test.mjs` uses an in-memory D1-shaped fake honouring
`INSERT OR IGNORE` semantics; `test/auth.test.mjs` shims D1 over
`node:sqlite` running the real migrations, with Apple/Google JWKS stubbed
by locally signed RS256 JWTs. Covered: health, base64 + raw-image
identify, exact response keys, bad input 400, oversized 413, AI failure
502, rate-limit 429, category mapping, field clamping, fence/prose-
tolerant JSON parsing, claim first/repeat/self/other-device/different-
model, claim normalization collisions, claim validation 400/405/503,
claim rate-limit 429, claim device-id hashing, email register/duplicate/
wrong-password/me/logout/delete, garage put/get auth-required/round-trip/
overwrite/validation, Apple JWT + audience, Google not-configured and
verified-email linking, auth rate-limit 429.

## Deploy

Live at https://grand-vault-api.abdulrahman-apps.workers.dev (account
subdomain `abdulrahman-apps`). Bindings: `AI` (Workers AI), `DB` (D1
`grand-vault`, `979b36ce-2faf-4f21-b32c-6d7aa9b32cfa`). Vars:
`RATE_LIMIT_PER_DAY=30`, `CLAIM_RATE_LIMIT_PER_DAY=60`,
`AUTH_RATE_LIMIT_PER_DAY=60`, `SYNC_RATE_LIMIT_PER_DAY=300`,
`GOOGLE_CLIENT_IDS` set to the Grand Vault iOS client ID. No required secrets;
optional `DEVICE_SALT` secret (hash salt — set it before launch or not at
all, since changing it invalidates sessions and device links).

Deploying the accounts + garage-sync upgrade (exact steps):

```sh
cd ~/workspace/grand-vault/backend
npm install            # wrangler is a devDependency; skip if installed
npx wrangler login     # his Cloudflare account (one-time)
npm test               # 19 tests, no account needed

# 1. Apply the accounts/sync schema to the live D1 database.
#    Idempotent (CREATE TABLE/INDEX IF NOT EXISTS), claims untouched.
#    The Worker also creates these lazily, so order vs deploy is safe —
#    run it anyway so the schema is explicit.
npx wrangler d1 execute grand-vault --remote --file=migrations/0002_accounts_sync.sql

# 2. (Optional, before first accounts deploy only) hash salt secret:
# npx wrangler secret put DEVICE_SALT

# 3. Deploy the Worker (vars + bindings come from wrangler.toml).
npx wrangler deploy    # prints https://grand-vault-api.abdulrahman-apps.workers.dev

# 4. Smoke-test.
curl https://grand-vault-api.abdulrahman-apps.workers.dev/health
curl https://grand-vault-api.abdulrahman-apps.workers.dev/auth/me
#    -> {"error":"unauthorized"} with status 401 (expected without a token)
curl -X POST https://grand-vault-api.abdulrahman-apps.workers.dev/auth/google \
  -H 'content-type: application/json' -d '{"idToken":"x.y.z"}'
#    -> {"error":"google_not_configured"} with status 503 until step 5

# 5. When Google Sign-In client IDs exist: fill GOOGLE_CLIENT_IDS in
#    wrangler.toml (comma-separated iOS + web client IDs), then redeploy.
#    Editing the var in wrangler.toml + `npx wrangler deploy` is the way;
#    there is no separate secret to set for it.
npx wrangler deploy
```

Notes:

- `npx wrangler d1 migrations apply grand-vault --remote` is **not** the
  route here: the original `migrations/claims.sql` was applied with
  `d1 execute --file`, outside wrangler's migration tracking, so keep
  using `d1 execute --remote --file=…` for each new migration file (they
  are written idempotent for exactly that).
- Fresh-account bootstrap (only if the D1 database did not exist):
  `npx wrangler d1 create grand-vault`, paste the printed `database_id`
  into `wrangler.toml`, then run both migration files with
  `d1 execute --remote --file=migrations/claims.sql` and
  `--file=migrations/0002_accounts_sync.sql` before `wrangler deploy`.

First-ever use of the Meta model on a fresh account needs the license
agreement once (already done here; the Worker also retries with an
"agree" call automatically):

```sh
curl https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/ai/run/@cf/meta/llama-3.2-11b-vision-instruct \
  -X POST -H "Authorization: Bearer $CLOUDFLARE_AUTH_TOKEN" \
  -d '{ "prompt": "agree" }'
```

## Placeholders / known limits

- **Google Sign-In is configured** with the iOS client ID in
  `wrangler.toml` (deploy needed for it to take effect live).
- Accounts have no email verification or password-reset flow yet; an email
  account's address is taken as typed (provider sign-ins only link on a
  *verified* email). Garage sync is last-write-wins with no merge.
- Identification quality is the model's: expect solid make/model on common
  cars, shakier year/trim/value, and honest low confidence on odd angles.
  Value is a model estimate, not a market quote — the app should present
  it as an estimate.
- Rate limit is approximate (see above); App Attest is the v2 fix. Note
  for `/claim`: without App Attest, anyone who finds the URL could squat
  make+model first-claims at 60/day/IP — App Attest (or an app secret
  check) is the fix before a big push.
- Claim identity is make+model only (no year/trim), and normalization is
  spelling-based: a misidentified or variant-spelled model (e.g. "RAV 4"
  vs "RAV4") is a different registry key.
- No caching of results: the same photo scanned twice costs two inferences.
  A content-hash cache could be added if the free allocation gets tight.
- Fallback models if this one is ever retired: `@cf/llava-hf/llava-1.5-7b-hf`
  (older/weaker) or whatever free vision model replaces it — change
  `MODEL` in `src/index.js` and re-test; the response contract stays.
