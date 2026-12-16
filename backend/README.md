# Grand Vault — backend

Real car identification for the iOS scanner: a Cloudflare Worker calling a
free Workers AI vision model, plus a D1-backed "World First" claim registry
(the first person ever to scan a given make+model). No user API key, no app
secret, no paid service, nothing embedded in the app. This replaces the
on-device guesser that returned the first catalog entry per body category.

## Architecture

```
iOS app ──HTTPS/JSON (base64 JPEG)──▶ Worker (src/index.js)
                                          ├─ env.AI.run ─▶ Workers AI vision model
                                          └─ env.DB ─────▶ D1 "grand-vault" (claims)
```

- **Model:** `@cf/meta/llama-3.2-11b-vision-instruct` — free-tier vision
  model on Workers AI, good enough at make/model/year from a photo and
  follows strict-JSON prompts. Meta models need a one-time license
  agreement per account: already agreed for this account on 2026-12-16
  (the Worker also auto-agrees and retries once if it ever hits the
  model-agreement error 5016 again).
- **Prompt:** identify the vehicle, return ONLY strict JSON;
  `is_real_vehicle=false` for screens/toys/scale models/prints/no vehicle;
  best-guess make/model/year even when uncertain, with honest confidence;
  value = typical used USD market value.
- **Server-side sanitation:** the reply is parsed robustly (code fences /
  prose stripped), then every field is validated/clamped — year
  1950–2027 (out-of-range → null), value $300–$5,000,000, confidence 0–1,
  strings trimmed and length-capped, `body_category` mapped onto the app's
  fixed list (below), unknown → `Other`. A "real vehicle" reply with no
  make and no model is treated as an AI failure (502), not an answer.
- **Photos are not stored.** The image goes to Workers AI for the one
  inference call and is gone. State kept: the rate-limit counters (hashed
  IP + UTC date, in the Cache API) and the World First claim registry in
  D1 (normalized make+model, device id, claim timestamp — no photos).

## API

Base URL: `https://grand-vault-api.abdulrahman-apps.workers.dev`
CORS is permissive (`*`) for GET/POST; no auth header needed — the rate
limit is the guard.

| Route | Body | Returns |
|---|---|---|
| `GET /health` | — | `{ok:true, service:"grand-vault-api", ai_model:"<model id>"}` |
| `POST /identify` | `{"image_base64":"<base64 JPEG>"}` (app downscales to ≤1024px, quality ~0.7) or a raw `image/jpeg` body | identification (below) |
| `POST /claim` | `{"make":"Toyota","model":"RAV4","device_id":"<id>"}` | `{world_first, make, model}` (below) |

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
  (schema: `migrations/claims.sql`), bound as `DB`. The claim is one
  atomic `INSERT OR IGNORE`; `world_first` is whether that insert actually
  inserted (`meta.changes == 1`), so concurrent first claims can't both win.
- **Validation:** `make`/`model` non-empty strings ≤80 chars (and
  non-empty after normalization), `device_id` non-empty string ≤128 chars,
  body ≤4 KB. No photo involved.
- **Rate limit:** ~60 claims/day/IP (`CLAIM_RATE_LIMIT_PER_DAY`), separate
  counter from `/identify`, same Cache API pattern.

Errors are `{"error":"<code>"}`:

| Status | Code | When |
|---|---|---|
| 400 | `bad_input` | identify: not JSON / missing or invalid base64 / not an image. claim: not JSON / missing, empty, non-string or over-length make/model/device_id |
| 404 | `not_found` | unknown route |
| 405 | `method_not_allowed` | wrong method on a known route |
| 413 | `payload_too_large` | identify body over 2 MB; claim body over 4 KB |
| 429 | `rate_limited` | over ~30 identifies/day or ~60 claims/day from this IP |
| 502 | `ai_failure` | Workers AI error or unparseable/empty identification |
| 503 | `claim_unavailable` | claim registry (D1) unreachable / binding missing |

## Rate limit & abuse (v1)

- **~30 identifies/day/IP** (`RATE_LIMIT_PER_DAY` var), counted in the
  Cache API keyed by SHA-256(IP) + UTC date, expiring at UTC midnight.
  Approximate by design: cache is per-datacenter and increments race, so
  treat it as a speed bump, not a hard quota.
- **~60 claims/day/IP** (`CLAIM_RATE_LIMIT_PER_DAY` var), its own counter
  bucket, same approximate Cache API pattern. The atomic primary-key
  insert is the real guard: a claim can only ever be won once.
- **Payload caps** (checked on content-length and on the actual body):
  2 MB for `/identify`, 4 KB for `/claim`.
- No app secret: anyone who finds the URL can spend the free AI allocation
  at 30/day/IP. **v2 hardening** before a big push: Apple App Attest to
  prove requests come from the real app, and/or Cloudflare rate-limiting
  rules. Same note as the One Country Left backend.

## Free-tier limits

Verified against Cloudflare's Workers AI pricing (checked 2026-12-16):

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
npm test   # 13 tests, no Cloudflare account needed
```

`env.AI` is stubbed, `env.DB` is an in-memory D1-shaped fake honouring
`INSERT OR IGNORE` semantics, and the Cache API counter is faked. Covered:
health, base64 + raw-image identify, exact response keys, bad input 400,
oversized 413, AI failure 502, rate-limit 429, category mapping, field
clamping, fence/prose-tolerant JSON parsing, claim first/repeat/self/
other-device/different-model, claim normalization collisions, claim
validation 400/405/503, claim rate-limit 429.

## Deploy

Live since 2026-12-16 at
https://grand-vault-api.abdulrahman-apps.workers.dev (account subdomain
`abdulrahman-apps`), deployed via the Cloudflare API (connector) — same
route as One Country Left. Bindings: `AI` (Workers AI), `DB` (D1
`grand-vault`, `979b36ce-2faf-4f21-b32c-6d7aa9b32cfa`, `claims` table
applied from `migrations/claims.sql`), vars `RATE_LIMIT_PER_DAY=30` and
`CLAIM_RATE_LIMIT_PER_DAY=60`. No secrets to set. The `/claim` endpoint
and D1 registry were added and deployed live 2026-12-16.

Wrangler route, for reference / future redeploys:

```sh
cd backend
npm install
npx wrangler login     # his Cloudflare account (one-time)
# D1 already exists (id in wrangler.toml); on a fresh account:
#   npx wrangler d1 create grand-vault   # paste database_id into wrangler.toml
#   npx wrangler d1 execute grand-vault --remote --file=migrations/claims.sql
npm test
npx wrangler deploy    # prints https://grand-vault-api.abdulrahman-apps.workers.dev
curl https://grand-vault-api.abdulrahman-apps.workers.dev/health
```

First-ever use of the Meta model on a fresh account needs the license
agreement once (already done here; the Worker also retries with an
"agree" call automatically):

```sh
curl https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/ai/run/@cf/meta/llama-3.2-11b-vision-instruct \
  -X POST -H "Authorization: Bearer $CLOUDFLARE_AUTH_TOKEN" \
  -d '{ "prompt": "agree" }'
```

## Placeholders / known limits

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
