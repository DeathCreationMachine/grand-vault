# Grand Vault — backend

Real car identification for the iOS scanner: a Cloudflare Worker calling a
free Workers AI vision model. No user API key, no app secret, no paid
service, nothing embedded in the app. This replaces the on-device guesser
that returned the first catalog entry per body category.

## Architecture

```
iOS app ──HTTPS/JSON (base64 JPEG)──▶ Worker (src/index.js)
                                          │
                                          └─ env.AI.run ─▶ Workers AI vision model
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
  inference call and is gone; the only state kept is the rate-limit
  counter (hashed IP + UTC date, in the Cache API).

## API

Base URL: `https://grand-vault-api.abdulrahman-apps.workers.dev`
CORS is permissive (`*`) for GET/POST; no auth header needed — the rate
limit is the guard.

| Route | Body | Returns |
|---|---|---|
| `GET /health` | — | `{ok:true, service:"grand-vault-api", ai_model:"<model id>"}` |
| `POST /identify` | `{"image_base64":"<base64 JPEG>"}` (app downscales to ≤1024px, quality ~0.7) or a raw `image/jpeg` body | identification (below) |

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

Errors are `{"error":"<code>"}`:

| Status | Code | When |
|---|---|---|
| 400 | `bad_input` | not JSON / missing or invalid base64 / not an image |
| 404 | `not_found` | unknown route |
| 405 | `method_not_allowed` | wrong method on a known route |
| 413 | `payload_too_large` | request body over 2 MB |
| 429 | `rate_limited` | over ~30 identifies/day from this IP |
| 502 | `ai_failure` | Workers AI error or unparseable/empty identification |

## Rate limit & abuse (v1)

- **~30 identifies/day/IP** (`RATE_LIMIT_PER_DAY` var), counted in the
  Cache API keyed by SHA-256(IP) + UTC date, expiring at UTC midnight.
  Approximate by design: cache is per-datacenter and increments race, so
  treat it as a speed bump, not a hard quota.
- **2 MB payload cap** (checked on content-length and on the actual body).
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
npm test   # 9 tests, no Cloudflare account needed
```

`env.AI` is stubbed and the Cache API counter is faked. Covered: health,
base64 + raw-image identify, exact response keys, bad input 400,
oversized 413, AI failure 502, rate-limit 429, category mapping,
field clamping, fence/prose-tolerant JSON parsing.

## Deploy

Live since 2026-12-16 at
https://grand-vault-api.abdulrahman-apps.workers.dev (account subdomain
`abdulrahman-apps`), deployed via the Cloudflare API (connector) with the
`AI` binding and `RATE_LIMIT_PER_DAY=30` — same route as One Country Left.
No secrets to set.

Wrangler route, for reference / future redeploys:

```sh
cd backend
npm install
npx wrangler login     # his Cloudflare account (one-time)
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
- Rate limit is approximate (see above); App Attest is the v2 fix.
- No caching of results: the same photo scanned twice costs two inferences.
  A content-hash cache could be added if the free allocation gets tight.
- Fallback models if this one is ever retired: `@cf/llava-hf/llava-1.5-7b-hf`
  (older/weaker) or whatever free vision model replaces it — change
  `MODEL` in `src/index.js` and re-test; the response contract stays.
