// Grand Vault — car-identification backend (Cloudflare Worker + Workers AI).
//
// POST /identify with a photo -> make/model/year/value guess from a free
// Workers AI vision model. No user API key, no app secret, no paid service:
// the guard rails are a 2 MB payload cap and a ~30/day/IP rate limit.
// POST /claim records the first-ever claim of a make+model ("World First")
// in D1; exactly one claim per normalized make+model ever returns true.
// Optional accounts (Apple / Google / email, same contract as the One
// Country Left backend) plus garage backup/sync live under /auth/* and
// /sync/garage; guest scanning needs no account.
// See backend/README.md for the full contract.

export const MODEL = "@cf/meta/llama-3.2-11b-vision-instruct";
const MAX_BODY_BYTES = 2 * 1024 * 1024; // 2 MB request cap -> 413
const MAX_CLAIM_BODY_BYTES = 4 * 1024; // /claim JSON is tiny -> 413
const MAX_GARAGE_BODY_BYTES = 2 * 1024 * 1024; // /sync/garage cap -> 413
const DEFAULT_RATE_LIMIT_PER_DAY = 30; // /identify, per IP per UTC day -> 429
const DEFAULT_CLAIM_RATE_LIMIT_PER_DAY = 60; // /claim, per IP per UTC day
const DEFAULT_AUTH_RATE_LIMIT_PER_DAY = 60; // credential attempts / IP / day
const DEFAULT_SYNC_RATE_LIMIT_PER_DAY = 300; // garage uploads / IP / day

// The app's fixed category list. Anything the model says is mapped onto
// one of these server-side; unknown -> "Other".
export const CATEGORIES = [
  "Coupes", "Muscle", "Sports", "Super", "SUVs", "Sedans", "Compacts",
  "Motorcycles", "Off-Road", "Vans", "Utility", "Emergency", "Service",
  "Industrial", "Other",
];

const PROMPT = `You are identifying the vehicle in this photo for a car-spotting app.

Return ONLY a single strict JSON object, no markdown, no commentary, with exactly these fields:
{
  "is_real_vehicle": boolean,
  "make": string,
  "model": string,
  "year_estimate": integer or null,
  "year_range": [integer, integer] or null,
  "trim": string,
  "body_category": string,
  "color": string,
  "value_usd_estimate": integer or null,
  "confidence": number between 0 and 1
}

Rules:
- "is_real_vehicle" is true only for a real, full-size vehicle physically present in the scene. It is false for a vehicle shown on a screen/photo/poster/print, a toy, scale model, drawing, or if there is no vehicle at all.
- Always give your single best guess for make and model, even when uncertain, and set "confidence" honestly (low when unsure). Use "" for trim if unknown.
- "year_estimate" is your best single model year; "year_range" is the plausible range, e.g. [2018, 2022].
- "body_category" must be exactly one of: ${CATEGORIES.join(", ")}.
  Guidance: exotic supercars/hypercars = Super; classic American V8 coupes = Muscle; pickups and work trucks = Utility; police/fire/ambulance = Emergency; taxi/bus/delivery livery = Service; tractors/forklifts/construction = Industrial; lifted/4x4 trail rigs = Off-Road.
- "color" is the vehicle's main body color, one or two words.
- "value_usd_estimate" is the typical current used-market value in US dollars for that vehicle at that year (a plain integer, no commas, no dollar sign). Use null only if you truly cannot estimate.
- If is_real_vehicle is false, still fill make/model with what is depicted if recognizable, otherwise use "", set value_usd_estimate to null, and keep confidence honest.`;

// ---------------------------------------------------------------- helpers --

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
      "access-control-allow-origin": "*",
    },
  });
}

function error(code, status) {
  return json({ error: code }, status);
}

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text)
  );
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/**
 * Read a request body with a hard byte cap, streaming so an oversized or
 * chunked (no content-length) body is rejected without buffering it all.
 * Returns a Uint8Array, or null when the body is over the cap.
 */
async function readBytesCapped(request, maxBytes) {
  const declared = Number(request.headers.get("content-length"));
  if (Number.isFinite(declared) && declared > maxBytes) return null;
  if (!request.body || typeof request.body.getReader !== "function") {
    const body = new Uint8Array(await request.arrayBuffer());
    return body.length > maxBytes ? null : body;
  }
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.length;
    if (total > maxBytes) {
      try { await reader.cancel(); } catch { /* already closed */ }
      return null;
    }
    chunks.push(value);
  }
  const body = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.length;
  }
  return body;
}

/** Capped JSON body: {body} | {tooLarge:true} | {invalid:true}. */
async function readJsonBody(request, maxBytes) {
  const bytes = await readBytesCapped(request, maxBytes);
  if (bytes === null) return { tooLarge: true };
  try {
    const body = JSON.parse(new TextDecoder().decode(bytes) || "{}");
    if (!body || typeof body !== "object" || Array.isArray(body))
      return { invalid: true };
    return { body };
  } catch {
    return { invalid: true };
  }
}

function bytesToBase64(bytes) {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

/** Sniff the image type from magic bytes; null if it isn't an image we take. */
export function sniffMime(bytes) {
  if (bytes.length < 12) return null;
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff)
    return "image/jpeg";
  if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47)
    return "image/png";
  if (
    bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50
  )
    return "image/webp";
  if (bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46)
    return "image/gif";
  return null;
}

/** Map whatever the model called the body style onto the app's list. */
export function mapCategory(raw) {
  const s = String(raw || "").trim().toLowerCase();
  if (!s) return "Other";
  const exact = CATEGORIES.find((c) => c.toLowerCase() === s);
  if (exact) return exact;
  // Order matters: role-based categories beat body shape (a police SUV is
  // Emergency, a taxi sedan is Service).
  if (/police|fire|ambulance|emergency|rescue|patrol/.test(s)) return "Emergency";
  if (/taxi|cab\b|bus|shuttle|delivery|postal|service/.test(s)) return "Service";
  if (/tractor|forklift|excavator|bulldozer|crane|industrial|construction|dump/.test(s))
    return "Industrial";
  if (/motorcycle|motorbike|scooter|moped/.test(s)) return "Motorcycles";
  if (/hypercar|supercar|super\b|exotic/.test(s)) return "Super";
  if (/muscle/.test(s)) return "Muscle";
  if (/off.?road|4x4|trail|lifted|buggy|atv|utv/.test(s)) return "Off-Road";
  if (/pickup|truck|utility|flatbed|tow/.test(s)) return "Utility";
  if (/minivan|van\b|mpv/.test(s)) return "Vans";
  if (/suv|crossover|jeep/.test(s)) return "SUVs";
  if (/hatchback|compact|city car|kei/.test(s)) return "Compacts";
  if (/sports|sportscar|roadster|convertible|cabriolet/.test(s)) return "Sports";
  if (/coupe|coupé|2-door|two-door/.test(s)) return "Coupes";
  if (/sedan|saloon|4-door|four-door|wagon|estate/.test(s)) return "Sedans";
  return "Other";
}

/** Pull the JSON object out of a model reply, fences/prose and all. */
export function parseModelJson(text) {
  if (typeof text !== "string") return null;
  const stripped = text.replace(/```(?:json)?/gi, "").trim();
  const start = stripped.indexOf("{");
  const end = stripped.lastIndexOf("}");
  if (start === -1 || end <= start) return null;
  try {
    const parsed = JSON.parse(stripped.slice(start, end + 1));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? parsed
      : null;
  } catch {
    return null;
  }
}

function cleanString(value, maxLen) {
  if (typeof value !== "string") return "";
  return value.trim().replace(/\s+/g, " ").slice(0, maxLen);
}

function toNumber(value) {
  if (typeof value === "number") return value;
  if (typeof value === "string") {
    const n = Number(value.replace(/[^0-9.\-]/g, ""));
    return value.trim() && Number.isFinite(n) ? n : NaN;
  }
  return NaN;
}

function maxModelYear() {
  return new Date().getUTCFullYear() + 1; // next model year, never stale
}

function cleanYear(value) {
  const n = Math.round(toNumber(value));
  return Number.isFinite(n) && n >= 1950 && n <= maxModelYear() ? n : null;
}

/** Validate/clamp every model field into the exact response contract. */
export function sanitize(raw) {
  const isReal =
    raw.is_real_vehicle === true ||
    String(raw.is_real_vehicle).toLowerCase() === "true";

  const yearEstimate = cleanYear(raw.year_estimate);
  let yearRange = null;
  if (Array.isArray(raw.year_range) && raw.year_range.length >= 2) {
    const a = cleanYear(raw.year_range[0]);
    const b = cleanYear(raw.year_range[1]);
    if (a !== null && b !== null) yearRange = [Math.min(a, b), Math.max(a, b)];
  }
  if (!yearRange && yearEstimate !== null) {
    yearRange = [
      Math.max(1950, yearEstimate - 2),
      Math.min(maxModelYear(), yearEstimate + 2),
    ];
  }

  let value = Math.round(toNumber(raw.value_usd_estimate));
  value =
    isReal && Number.isFinite(value) && value > 0
      ? Math.min(5_000_000, Math.max(300, value))
      : null;

  let confidence = toNumber(raw.confidence);
  if (!Number.isFinite(confidence)) confidence = 0.3;
  if (confidence > 1 && confidence <= 100) confidence /= 100;
  confidence = Math.min(1, Math.max(0, confidence));

  return {
    is_real_vehicle: isReal,
    make: cleanString(raw.make, 60),
    model: cleanString(raw.model, 60),
    year_estimate: yearEstimate,
    year_range: yearRange,
    trim: cleanString(raw.trim, 60),
    body_category: mapCategory(raw.body_category),
    color: cleanString(raw.color, 40),
    value_usd_estimate: value,
    confidence: Math.round(confidence * 100) / 100,
    source: "workers-ai",
    ai_model: MODEL,
  };
}

// ------------------------------------------------------------- rate limit --

/**
 * ~N identifies/day/IP via a Cache API counter keyed by hashed IP + UTC
 * date. Approximate by design: cache is per-datacenter and increments race,
 * so this is a speed bump against abuse, not a hard quota. The real ceiling
 * is the Workers AI free allocation (see README).
 * Returns true when the request is over the limit.
 */
async function rateLimited(request, env, ctx, options = {}) {
  const limit =
    options.limit ||
    Number(env.RATE_LIMIT_PER_DAY) ||
    DEFAULT_RATE_LIMIT_PER_DAY;
  try {
    const cache = globalThis.caches && globalThis.caches.default;
    if (!cache) return false;
    // Only cf-connecting-ip is trustworthy (Cloudflare sets it and strips
    // spoofed copies); x-forwarded-for is client-controlled, so trusting
    // it would let anyone mint a fresh rate-limit bucket per request.
    const ip = request.headers.get("cf-connecting-ip") || "unknown";
    const day = new Date().toISOString().slice(0, 10); // UTC date
    // /identify keeps its original key shape; other buckets (e.g. /claim)
    // get their own counter so the quotas don't eat each other.
    const bucket = options.bucket ? `${options.bucket}/` : "";
    const key = new Request(
      `https://grand-vault-rate-limit.internal/${bucket}${day}/${await sha256Hex(ip)}`
    );
    const hit = await cache.match(key);
    const count = hit ? Number(await hit.text()) || 0 : 0;
    if (count >= limit) return true;
    const secondsToMidnight = Math.max(
      60,
      Math.floor(
        (Date.parse(day + "T00:00:00Z") + 86_400_000 - Date.now()) / 1000
      )
    );
    const put = cache.put(
      key,
      new Response(String(count + 1), {
        headers: { "cache-control": `max-age=${secondsToMidnight}` },
      })
    );
    if (ctx && ctx.waitUntil) ctx.waitUntil(put);
    else await put;
    return false;
  } catch {
    return false; // never let the counter take identification down
  }
}

// ------------------------------------------------------------------- AI ----

function extractText(aiResponse) {
  if (typeof aiResponse === "string") return aiResponse;
  if (!aiResponse || typeof aiResponse !== "object") return null;
  if (typeof aiResponse.response === "string") return aiResponse.response;
  if (aiResponse.result && typeof aiResponse.result.response === "string")
    return aiResponse.result.response;
  const choice = aiResponse.choices && aiResponse.choices[0];
  const content = choice && choice.message && choice.message.content;
  return typeof content === "string" ? content : null;
}

async function runModel(env, mime, base64) {
  const inputs = {
    messages: [
      {
        role: "system",
        content:
          "You identify vehicles in photos and answer with strict JSON only.",
      },
      { role: "user", content: PROMPT },
    ],
    image: `data:${mime};base64,${base64}`,
    max_tokens: 512,
    temperature: 0.1,
  };
  try {
    return await env.AI.run(MODEL, inputs);
  } catch (err) {
    // Meta models need a one-time license agreement per account; the first
    // call fails with a model-agreement error (5016). Agree, then retry once.
    const msg = String((err && err.message) || err);
    if (!/agree|license|5016/i.test(msg)) throw err;
    await env.AI.run(MODEL, { prompt: "agree" });
    return env.AI.run(MODEL, inputs);
  }
}

// ---------------------------------------------------------------- routes ---

async function identify(request, env, ctx) {
  const body = await readBytesCapped(request, MAX_BODY_BYTES);
  if (body === null) return error("payload_too_large", 413);
  if (body.length === 0) return error("bad_input", 400);

  const contentType = (request.headers.get("content-type") || "").toLowerCase();
  let imageBytes;
  if (contentType.startsWith("image/")) {
    imageBytes = body; // raw image body
  } else {
    let payload;
    try {
      payload = JSON.parse(new TextDecoder().decode(body));
    } catch {
      return error("bad_input", 400);
    }
    let b64 = payload && payload.image_base64;
    if (typeof b64 !== "string" || !b64.trim()) return error("bad_input", 400);
    b64 = b64.trim().replace(/^data:[^;]+;base64,/, "").replace(/\s/g, "");
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(b64) || b64.length < 100)
      return error("bad_input", 400);
    try {
      const binary = atob(b64);
      imageBytes = Uint8Array.from(binary, (c) => c.charCodeAt(0));
    } catch {
      return error("bad_input", 400);
    }
  }

  const mime = sniffMime(imageBytes);
  if (!mime) return error("bad_input", 400);

  if (await rateLimited(request, env, ctx))
    return error("rate_limited", 429);

  let parsed;
  try {
    const aiResponse = await runModel(env, mime, bytesToBase64(imageBytes));
    parsed = parseModelJson(extractText(aiResponse));
  } catch {
    return error("ai_failure", 502);
  }
  if (!parsed) return error("ai_failure", 502);

  const result = sanitize(parsed);
  // A "real vehicle" with no make or model at all is a failed identification,
  // not an answer the app can use.
  if (result.is_real_vehicle && !result.make && !result.model)
    return error("ai_failure", 502);
  return json(result);
}

/**
 * Normalize one claim part (make or model): lowercase, punctuation treated
 * as a separator (so "F-150" == "F 150", "Mercedes-Benz" == "mercedes
 * benz"), whitespace collapsed and trimmed. Letters/digits (any script)
 * are kept; everything else goes.
 */
export function normalizeClaimPart(value) {
  return String(value)
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s]+/gu, " ")
    .replace(/\s+/g, " ")
    .trim();
}

async function claim(request, env, ctx) {
  const { body: payload, invalid, tooLarge } =
    await readJsonBody(request, MAX_CLAIM_BODY_BYTES);
  if (tooLarge) return error("payload_too_large", 413);
  if (invalid) return error("bad_input", 400);

  const { make, model, device_id: deviceId } = payload;
  const hasControlChars = (s) => /[\u0000-\u001f\u007f]/.test(s);
  if (
    typeof make !== "string" || !make.trim() || make.trim().length > 80 ||
    hasControlChars(make) ||
    typeof model !== "string" || !model.trim() || model.trim().length > 80 ||
    hasControlChars(model) ||
    typeof deviceId !== "string" || !deviceId.trim() ||
    deviceId.trim().length > 128 || hasControlChars(deviceId)
  )
    return error("bad_input", 400);

  const normMake = normalizeClaimPart(make);
  const normModel = normalizeClaimPart(model);
  if (!normMake || !normModel) return error("bad_input", 400);

  const limit =
    Number(env.CLAIM_RATE_LIMIT_PER_DAY) ||
    DEFAULT_CLAIM_RATE_LIMIT_PER_DAY;
  if (await rateLimited(request, env, ctx, { limit, bucket: "claim" }))
    return error("rate_limited", 429);

  if (!env.DB || typeof env.DB.prepare !== "function")
    return error("claim_unavailable", 503);

  // Atomic first-claim: make_model is the primary key, so INSERT OR IGNORE
  // inserts (changes=1) only for the first claim ever; every later claim —
  // including the same device re-claiming — inserts nothing (changes=0).
  let result;
  try {
    // Store only a hash of the device id: the registry never needs the raw
    // id back, so there is no reason to keep it. (Rows claimed before this
    // change still hold the raw id; nothing reads the column.)
    const deviceHash = await sha256Hex(
      "grand-vault:claim-device:" + deviceId.trim()
    );
    result = await env.DB.prepare(
      "INSERT OR IGNORE INTO claims (make_model, device_id, claimed_at) VALUES (?, ?, ?)"
    )
      .bind(`${normMake}|${normModel}`, deviceHash, new Date().toISOString())
      .run();
  } catch {
    return error("claim_unavailable", 503);
  }
  const inserted = Boolean(result && result.meta && result.meta.changes === 1);
  return json({ world_first: inserted, make: normMake, model: normModel });
}

// ------------------------------------------------------------------ auth ---
// Optional accounts, mirroring the One Country Left backend contract so the
// iOS AuthManager is shared: displayName carries the Grand Vault alias
// (an `alias` field is accepted too), signing in links the device, and
// responses are {ok:true, token?, user:{...}}.
//
// Providers: Sign in with Apple (identity token verified against Apple
// JWKS, audience = bundle id), Google (ID token verified against Google
// JWKS, audience from GOOGLE_CLIENT_IDS / GOOGLE_CLIENT_ID vars), and
// email+password (PBKDF2-HMAC-SHA256 via WebCrypto, per-user salt, never
// plaintext). Sessions are random bearer tokens; only a SHA-256 hash is
// stored. Garage sync stores one JSON backup blob per user.

const APPLE_ISSUER = "https://appleid.apple.com";
const APPLE_JWKS_URL = "https://appleid.apple.com/auth/keys";
const APPLE_AUDIENCE = "com.abdulrahman.grandvault"; // bundle id
const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];
const GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs";
const DAY_MS = 86400000;
const SESSION_TTL_MS = 90 * DAY_MS;
const PBKDF2_ITERATIONS = 100000;
const AUTH_MAX_BODY_BYTES = 16384; // identity tokens exceed the claim cap
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const UUID_RE =
  /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

const AUTH_TABLES_SQL = [
  `CREATE TABLE IF NOT EXISTS users (
     id TEXT PRIMARY KEY,
     email TEXT,
     display_name TEXT,
     password_hash TEXT,
     password_salt TEXT,
     password_iterations INTEGER,
     apple_sub TEXT,
     google_sub TEXT,
     created_at INTEGER NOT NULL,
     updated_at INTEGER NOT NULL
   )`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
     ON users (email) WHERE email IS NOT NULL`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_apple_sub
     ON users (apple_sub) WHERE apple_sub IS NOT NULL`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub
     ON users (google_sub) WHERE google_sub IS NOT NULL`,
  `CREATE TABLE IF NOT EXISTS sessions (
     token_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     device_hash TEXT,
     created_at INTEGER NOT NULL,
     expires_at INTEGER NOT NULL,
     last_seen INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id)`,
  `CREATE TABLE IF NOT EXISTS user_devices (
     device_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     linked_at INTEGER NOT NULL
   )`,
  `CREATE INDEX IF NOT EXISTS idx_user_devices_user ON user_devices (user_id)`,
  `CREATE TABLE IF NOT EXISTS garage_backups (
     user_id TEXT PRIMARY KEY,
     garage_json TEXT NOT NULL,
     alias TEXT,
     garage_value REAL NOT NULL DEFAULT 0,
     scan_count INTEGER NOT NULL DEFAULT 0,
     updated_at INTEGER NOT NULL
   )`,
];

const authTablesReadyFor = new WeakSet();
/** Idempotent; also shipped as migrations/0002_accounts_sync.sql. Safe to
 *  run lazily so a deploy that forgets the migration still works. */
async function ensureAuthTables(env) {
  if (authTablesReadyFor.has(env.DB)) return;
  for (const sql of AUTH_TABLES_SQL) {
    await env.DB.prepare(sql).run();
  }
  authTablesReadyFor.add(env.DB);
}

function dbReady(env) {
  return Boolean(env.DB && typeof env.DB.prepare === "function");
}

/** Optional secret salt for device/session hashes. Tokens and device ids
 *  are high-entropy, so hashing is safe without it; setting DEVICE_SALT
 *  (wrangler secret put DEVICE_SALT) adds defence in depth. Changing it
 *  invalidates existing sessions and device links. */
function hashNamespace(env) {
  return String(env.DEVICE_SALT || "grand-vault");
}

async function deviceHash(env, device) {
  return sha256Hex(hashNamespace(env) + ":device:" + device.toLowerCase());
}

async function sessionTokenHash(env, token) {
  return sha256Hex(hashNamespace(env) + ":session:" + token);
}

function base64UrlEncode(bytes) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/")
    .padEnd(Math.ceil(text.length / 4) * 4, "=");
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

function randomToken() {
  return base64UrlEncode(crypto.getRandomValues(new Uint8Array(32)));
}

const jwksCache = new Map(); // url -> {keys, fetchedAt}
async function fetchJwks(url) {
  const cached = jwksCache.get(url);
  if (cached && Date.now() - cached.fetchedAt < 3600000) return cached.keys;
  const res = await fetch(url);
  if (!res.ok) throw new Error("jwks_fetch_failed");
  const body = await res.json();
  const keys = Array.isArray(body.keys) ? body.keys : [];
  jwksCache.set(url, { keys, fetchedAt: Date.now() });
  return keys;
}

/** Verify an RS256 JWT against a JWKS endpoint. Returns claims or null. */
async function verifyJwt(token, { jwksUrl, issuers, audiences, now }) {
  if (typeof token !== "string" || token.length > 8192) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  let header, claims;
  try {
    header = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[0])));
    claims = JSON.parse(new TextDecoder().decode(base64UrlDecode(parts[1])));
  } catch {
    return null;
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string") return null;
  if (!issuers.includes(claims.iss)) return null;
  const auds = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!auds.some((a) => audiences.includes(a))) return null;
  const nowSec = Math.floor(now / 1000);
  if (typeof claims.exp !== "number" || claims.exp <= nowSec) return null;
  if (typeof claims.nbf === "number" && claims.nbf > nowSec + 60) return null;
  if (typeof claims.sub !== "string" || !claims.sub) return null;

  let keys;
  try {
    keys = await fetchJwks(jwksUrl);
  } catch {
    return null;
  }
  let jwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  if (!jwk) {
    jwksCache.delete(jwksUrl); // key rotation: refetch once
    try {
      keys = await fetchJwks(jwksUrl);
    } catch {
      return null;
    }
    jwk = keys.find((k) => k.kid === header.kid && k.kty === "RSA");
  }
  if (!jwk) return null;
  try {
    const key = await crypto.subtle.importKey(
      "jwk",
      { kty: "RSA", n: jwk.n, e: jwk.e, alg: "RS256", ext: true },
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"]
    );
    const valid = await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      key,
      base64UrlDecode(parts[2]),
      new TextEncoder().encode(parts[0] + "." + parts[1])
    );
    return valid ? claims : null;
  } catch {
    return null;
  }
}

async function hashPassword(password, saltBytes, iterations) {
  const material = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: saltBytes, iterations },
    material,
    256
  );
  return base64UrlEncode(new Uint8Array(bits));
}

function timingSafeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length)
    return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function publicUser(env, userId) {
  const user = await env.DB
    .prepare(
      `SELECT id, email, display_name, password_hash, apple_sub, google_sub,
              created_at FROM users WHERE id = ?`
    )
    .bind(userId)
    .first();
  if (!user) return null;
  const providers = [];
  if (user.password_hash) providers.push("email");
  if (user.apple_sub) providers.push("apple");
  if (user.google_sub) providers.push("google");
  const devices = await env.DB
    .prepare("SELECT COUNT(*) AS n FROM user_devices WHERE user_id = ?")
    .bind(userId)
    .first();
  return {
    id: user.id,
    email: user.email,
    displayName: user.display_name,
    providers,
    linkedDevices: devices ? devices.n : 0,
    createdAt: new Date(user.created_at).toISOString(),
  };
}

async function linkDevice(env, userId, device, now) {
  if (typeof device !== "string" || !UUID_RE.test(device)) return false;
  const hash = await deviceHash(env, device);
  await env.DB
    .prepare(
      `INSERT INTO user_devices (device_hash, user_id, linked_at) VALUES (?, ?, ?)
       ON CONFLICT(device_hash) DO UPDATE SET
         user_id = excluded.user_id, linked_at = excluded.linked_at`
    )
    .bind(hash, userId, now)
    .run();
  return true;
}

async function createSession(env, userId, device, now) {
  const token = randomToken();
  const hash =
    typeof device === "string" && UUID_RE.test(device)
      ? await deviceHash(env, device)
      : null;
  await env.DB
    .prepare(
      `INSERT INTO sessions
         (token_hash, user_id, device_hash, created_at, expires_at, last_seen)
       VALUES (?, ?, ?, ?, ?, ?)`
    )
    .bind(await sessionTokenHash(env, token), userId, hash, now,
          now + SESSION_TTL_MS, now)
    .run();
  if (device) await linkDevice(env, userId, device, now);
  return token;
}

async function authSuccess(env, userId, device, now) {
  const token = await createSession(env, userId, device, now);
  return json({
    ok: true,
    token,
    expiresAt: new Date(now + SESSION_TTL_MS).toISOString(),
    user: await publicUser(env, userId),
  });
}

function bearerToken(request) {
  const match = /^Bearer\s+(.+)$/i.exec(
    (request.headers.get("authorization") || "").trim()
  );
  return match ? match[1].trim() : null;
}

/** Resolve Authorization: Bearer <token> to a user id, or null. */
async function sessionUserId(request, env, now) {
  const token = bearerToken(request);
  if (!token || !dbReady(env)) return null;
  await ensureAuthTables(env);
  const tokenHash = await sessionTokenHash(env, token);
  const row = await env.DB
    .prepare("SELECT user_id, expires_at FROM sessions WHERE token_hash = ?")
    .bind(tokenHash)
    .first();
  if (!row) return null;
  if (row.expires_at <= now) {
    await env.DB
      .prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(tokenHash)
      .run()
      .catch(() => {});
    return null;
  }
  return row.user_id;
}

/** displayName carries the alias; `alias` is accepted as a synonym. */
function cleanDisplayName(body) {
  const value =
    body && typeof body.displayName === "string" ? body.displayName
    : body && typeof body.alias === "string" ? body.alias
    : null;
  if (value === null) return null;
  const trimmed = value.trim().replace(/\s+/g, " ").slice(0, 80);
  return trimmed || null;
}

async function readAuthBody(request) {
  const { body, invalid, tooLarge } =
    await readJsonBody(request, AUTH_MAX_BODY_BYTES);
  if (tooLarge) return { response: error("payload_too_large", 413) };
  if (invalid) return { response: error("invalid_json", 400) };
  return { body };
}

/** Credential-attempt rate limit: same Cache API counter pattern (and
 *  approximate semantics) as /identify, in its own bucket. */
async function authRateLimited(request, env, ctx) {
  const limit =
    Number(env.AUTH_RATE_LIMIT_PER_DAY) || DEFAULT_AUTH_RATE_LIMIT_PER_DAY;
  return rateLimited(request, env, ctx, { limit, bucket: "auth" });
}
async function findOrCreateProviderUser(env, provider, claims, displayName, now) {
  const subColumn = provider === "apple" ? "apple_sub" : "google_sub";
  const existing = await env.DB
    .prepare(`SELECT id FROM users WHERE ${subColumn} = ?`)
    .bind(claims.sub)
    .first();
  if (existing) {
    if (displayName) {
      await env.DB
        .prepare(
          "UPDATE users SET display_name = COALESCE(display_name, ?), updated_at = ? WHERE id = ?"
        )
        .bind(displayName, now, existing.id)
        .run();
    }
    return existing.id;
  }
  const email =
    typeof claims.email === "string" && EMAIL_RE.test(claims.email.trim())
      ? claims.email.trim().toLowerCase()
      : null;
  const emailVerified =
    claims.email_verified === true || claims.email_verified === "true";
  // Same verified email as an existing account: attach this provider to it
  // instead of creating a duplicate account. An unverified email never
  // links (and is not stored if it would collide with an existing user).
  if (email && emailVerified) {
    const byEmail = await env.DB
      .prepare("SELECT id FROM users WHERE email = ?")
      .bind(email)
      .first();
    if (byEmail) {
      await env.DB
        .prepare(
          `UPDATE users SET ${subColumn} = ?, updated_at = ?
            WHERE id = ? AND ${subColumn} IS NULL`
        )
        .bind(claims.sub, now, byEmail.id)
        .run();
      const linked = await env.DB
        .prepare(`SELECT id FROM users WHERE ${subColumn} = ?`)
        .bind(claims.sub)
        .first();
      if (linked) return linked.id;
      // That account already has a different subject for this provider:
      // fall through and create a separate account without the email.
    }
  }
  let storeEmail = email;
  if (storeEmail && !emailVerified) {
    const clash = await env.DB
      .prepare("SELECT id FROM users WHERE email = ?")
      .bind(storeEmail)
      .first();
    if (clash) storeEmail = null;
  }
  const userId = crypto.randomUUID();
  try {
    await env.DB
      .prepare(
        `INSERT INTO users (id, email, display_name, ${subColumn}, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?)`
      )
      .bind(userId, storeEmail, displayName || null, claims.sub, now, now)
      .run();
  } catch {
    // Lost a race with a concurrent first sign-in: use the winner's row.
    const winner = await env.DB
      .prepare(`SELECT id FROM users WHERE ${subColumn} = ?`)
      .bind(claims.sub)
      .first();
    if (winner) return winner.id;
    throw new Error("provider_user_create_failed");
  }
  return userId;
}

async function handleAuthApple(request, env, ctx, now) {
  if (await authRateLimited(request, env, ctx))
    return error("rate_limited", 429);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  if (!dbReady(env)) return error("auth_unavailable", 503);
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.identityToken ?? body.identity_token, {
    jwksUrl: env.APPLE_JWKS_URL || APPLE_JWKS_URL,
    issuers: [APPLE_ISSUER],
    audiences: [env.APPLE_AUDIENCE || APPLE_AUDIENCE],
    now,
  });
  if (!claims) return error("invalid_apple_token", 401);
  const userId = await findOrCreateProviderUser(
    env, "apple", claims, cleanDisplayName(body), now
  );
  return authSuccess(env, userId, body.device, now);
}

function googleAudiences(env) {
  return String(env.GOOGLE_CLIENT_IDS || env.GOOGLE_CLIENT_ID || "")
    .split(",").map((s) => s.trim()).filter(Boolean)
    .filter((s) => !s.startsWith("TODO"));
}

async function handleAuthGoogle(request, env, ctx, now) {
  if (await authRateLimited(request, env, ctx))
    return error("rate_limited", 429);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const audiences = googleAudiences(env);
  if (audiences.length === 0) return error("google_not_configured", 503);
  if (!dbReady(env)) return error("auth_unavailable", 503);
  await ensureAuthTables(env);
  const claims = await verifyJwt(body.idToken ?? body.id_token, {
    jwksUrl: env.GOOGLE_JWKS_URL || GOOGLE_JWKS_URL,
    issuers: GOOGLE_ISSUERS,
    audiences,
    now,
  });
  if (!claims) return error("invalid_google_token", 401);
  const displayName =
    cleanDisplayName(body) ||
    (typeof claims.name === "string" ? claims.name.trim().slice(0, 80) || null : null);
  const userId = await findOrCreateProviderUser(
    env, "google", claims, displayName, now
  );
  return authSuccess(env, userId, body.device, now);
}

function validCredentials(body) {
  const email =
    typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!EMAIL_RE.test(email) || email.length > 254) return null;
  if (password.length < 8 || password.length > 200) return null;
  return { email, password };
}

async function handleEmailRegister(request, env, ctx, now) {
  if (await authRateLimited(request, env, ctx))
    return error("rate_limited", 429);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_email_or_password", 400);
  if (!dbReady(env)) return error("auth_unavailable", 503);
  await ensureAuthTables(env);
  const existing = await env.DB
    .prepare("SELECT id FROM users WHERE email = ?")
    .bind(creds.email)
    .first();
  if (existing) return error("email_already_registered", 409);
  const saltBytes = crypto.getRandomValues(new Uint8Array(16));
  const passwordHash =
    await hashPassword(creds.password, saltBytes, PBKDF2_ITERATIONS);
  const userId = crypto.randomUUID();
  try {
    await env.DB
      .prepare(
        `INSERT INTO users
           (id, email, display_name, password_hash, password_salt,
            password_iterations, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(userId, creds.email, cleanDisplayName(body), passwordHash,
            base64UrlEncode(saltBytes), PBKDF2_ITERATIONS, now, now)
      .run();
  } catch {
    return error("email_already_registered", 409); // unique-index race
  }
  return authSuccess(env, userId, body.device, now);
}

async function handleEmailLogin(request, env, ctx, now) {
  if (await authRateLimited(request, env, ctx))
    return error("rate_limited", 429);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  const creds = validCredentials(body);
  if (!creds) return error("invalid_credentials", 401);
  if (!dbReady(env)) return error("auth_unavailable", 503);
  await ensureAuthTables(env);
  const user = await env.DB
    .prepare(
      `SELECT id, password_hash, password_salt, password_iterations
         FROM users WHERE email = ?`
    )
    .bind(creds.email)
    .first();
  // Always run PBKDF2 so unknown emails cost the same as wrong passwords.
  const saltBytes = user && user.password_salt
    ? base64UrlDecode(user.password_salt)
    : new Uint8Array(16);
  const iterations =
    user && user.password_iterations ? user.password_iterations : PBKDF2_ITERATIONS;
  const candidate = await hashPassword(creds.password, saltBytes, iterations);
  if (!user || !user.password_hash ||
      !timingSafeEqual(candidate, user.password_hash))
    return error("invalid_credentials", 401);
  return authSuccess(env, user.id, body.device, now);
}

async function handleAuthMe(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const user = await publicUser(env, userId);
  if (!user) return error("unauthorized", 401);
  return json({ ok: true, user });
}

async function handleLinkDevice(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const { body, response } = await readAuthBody(request);
  if (response) return response;
  if (!(await linkDevice(env, userId, body.device, now)))
    return error("invalid_device", 400);
  return json({ ok: true, user: await publicUser(env, userId) });
}

async function handleAuthLogout(request, env) {
  const token = bearerToken(request);
  if (token && dbReady(env)) {
    await ensureAuthTables(env);
    await env.DB
      .prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(await sessionTokenHash(env, token))
      .run();
  }
  return json({ ok: true });
}

/** Apple requires in-app account deletion. Removes the user, every
 *  session, device links and the garage backup. World First claims are a
 *  global registry keyed by hashed device id and are not rewritten. */
async function handleDeleteAccount(request, env, ctx, now) {
  if (await authRateLimited(request, env, ctx))
    return error("rate_limited", 429);
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  await env.DB.prepare("DELETE FROM garage_backups WHERE user_id = ?")
    .bind(userId).run();
  await env.DB.prepare("DELETE FROM user_devices WHERE user_id = ?")
    .bind(userId).run();
  await env.DB.prepare("DELETE FROM sessions WHERE user_id = ?")
    .bind(userId).run();
  await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(userId).run();
  return json({ ok: true, deleted: true });
}

// ------------------------------------------------------------------ sync ---

function cleanGarageMeta(body, garage) {
  const rawValue = body.garage_value ?? body.garageValue;
  const rawCount = body.scan_count ?? body.scanCount;
  let garageValue = 0;
  let scanCount = Array.isArray(garage) ? garage.length : 0;
  if (rawValue !== undefined) {
    if (typeof rawValue !== "number" || !Number.isFinite(rawValue) ||
        rawValue < 0 || rawValue > 1e12)
      return null;
    garageValue = rawValue;
  }
  if (rawCount !== undefined) {
    if (typeof rawCount !== "number" || !Number.isInteger(rawCount) ||
        rawCount < 0 || rawCount > 1_000_000)
      return null;
    scanCount = rawCount;
  }
  return { garageValue, scanCount };
}

async function handleGaragePut(request, env, ctx, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const limit =
    Number(env.SYNC_RATE_LIMIT_PER_DAY) || DEFAULT_SYNC_RATE_LIMIT_PER_DAY;
  if (await rateLimited(request, env, ctx, { limit, bucket: "sync" }))
    return error("rate_limited", 429);
  const { body, invalid, tooLarge } =
    await readJsonBody(request, MAX_GARAGE_BODY_BYTES);
  if (tooLarge) return error("payload_too_large", 413);
  if (invalid) return error("invalid_json", 400);
  const garage = body.garage;
  if (garage === undefined || garage === null ||
      (typeof garage !== "object"))
    return error("bad_input", 400);
  const meta = cleanGarageMeta(body, garage);
  if (!meta) return error("bad_input", 400);
  const alias = cleanDisplayName(body);
  await env.DB
    .prepare(
      `INSERT INTO garage_backups
         (user_id, garage_json, alias, garage_value, scan_count, updated_at)
       VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT(user_id) DO UPDATE SET
         garage_json = excluded.garage_json,
         alias = COALESCE(excluded.alias, garage_backups.alias),
         garage_value = excluded.garage_value,
         scan_count = excluded.scan_count,
         updated_at = excluded.updated_at`
    )
    .bind(userId, JSON.stringify(garage), alias,
          meta.garageValue, meta.scanCount, now)
    .run();
  if (alias) {
    await env.DB
      .prepare("UPDATE users SET display_name = ?, updated_at = ? WHERE id = ?")
      .bind(alias, now, userId)
      .run();
  }
  return json({
    ok: true,
    alias,
    garage_value: meta.garageValue,
    garageValue: meta.garageValue,
    scan_count: meta.scanCount,
    scanCount: meta.scanCount,
    updated_at: new Date(now).toISOString(),
    updatedAt: new Date(now).toISOString(),
  });
}

async function handleGarageGet(request, env, now) {
  const userId = await sessionUserId(request, env, now);
  if (!userId) return error("unauthorized", 401);
  const row = await env.DB
    .prepare(
      `SELECT garage_json, alias, garage_value, scan_count, updated_at
         FROM garage_backups WHERE user_id = ?`
    )
    .bind(userId)
    .first();
  if (!row) {
    return json({
      ok: true, garage: null, alias: null, displayName: null,
      garage_value: 0, garageValue: 0, scan_count: 0, scanCount: 0,
      updated_at: null, updatedAt: null,
    });
  }
  let garage = null;
  try { garage = JSON.parse(row.garage_json); } catch { garage = null; }
  const updatedAt = new Date(row.updated_at).toISOString();
  return json({
    ok: true,
    garage,
    alias: row.alias,
    displayName: row.alias,
    garage_value: row.garage_value,
    garageValue: row.garage_value,
    scan_count: row.scan_count,
    scanCount: row.scan_count,
    updated_at: updatedAt,
    updatedAt,
  });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";
    const now = Date.now();
    const method = request.method;

    try {
      if (method === "OPTIONS") {
        return new Response(null, {
          status: 204,
          headers: {
            "access-control-allow-origin": "*",
            "access-control-allow-methods": "GET, POST, PUT, DELETE, OPTIONS",
            "access-control-allow-headers": "content-type, authorization",
            "access-control-max-age": "86400",
          },
        });
      }

      // Known routes: wrong method is 405, unknown path is 404.
      const routes = {
        "/health": { GET: () =>
          json({ ok: true, service: "grand-vault-api", ai_model: MODEL }) },
        "/identify": { POST: () => identify(request, env, ctx) },
        "/claim": { POST: () => claim(request, env, ctx) },
        "/auth/email/register": {
          POST: () => handleEmailRegister(request, env, ctx, now) },
        "/auth/email/login": {
          POST: () => handleEmailLogin(request, env, ctx, now) },
        "/auth/apple": { POST: () => handleAuthApple(request, env, ctx, now) },
        "/auth/google": {
          POST: () => handleAuthGoogle(request, env, ctx, now) },
        "/auth/logout": { POST: () => handleAuthLogout(request, env) },
        "/auth/link-device": {
          POST: () => handleLinkDevice(request, env, now) },
        "/auth/me": {
          GET: () => handleAuthMe(request, env, now),
          DELETE: () => handleDeleteAccount(request, env, ctx, now),
        },
        // Aliases for the same account-deletion handler.
        "/auth/account": {
          DELETE: () => handleDeleteAccount(request, env, ctx, now) },
        "/auth/delete": {
          POST: () => handleDeleteAccount(request, env, ctx, now) },
        "/sync/garage": {
          PUT: () => handleGaragePut(request, env, ctx, now),
          GET: () => handleGarageGet(request, env, now),
        },
      };

      const route = routes[path];
      if (!route) return error("not_found", 404);
      const handler = route[method];
      if (!handler) return error("method_not_allowed", 405);
      return await handler();
    } catch (err) {
      // Never leak internals: log server-side, answer with a bare code.
      console.error("worker error", err && err.stack ? err.stack : err);
      return error("internal", 500);
    }
  },
};
