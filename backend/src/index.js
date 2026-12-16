// Grand Vault — car-identification backend (Cloudflare Worker + Workers AI).
//
// POST /identify with a photo -> make/model/year/value guess from a free
// Workers AI vision model. No user API key, no app secret, no paid service:
// the guard rails are a 2 MB payload cap and a ~30/day/IP rate limit.
// POST /claim records the first-ever claim of a make+model ("World First")
// in D1; exactly one claim per normalized make+model ever returns true.
// See backend/README.md for the full contract.

export const MODEL = "@cf/meta/llama-3.2-11b-vision-instruct";
const MAX_BODY_BYTES = 2 * 1024 * 1024; // 2 MB request cap -> 413
const MAX_CLAIM_BODY_BYTES = 4 * 1024; // /claim JSON is tiny -> 413
const DEFAULT_RATE_LIMIT_PER_DAY = 30; // /identify, per IP per UTC day -> 429
const DEFAULT_CLAIM_RATE_LIMIT_PER_DAY = 60; // /claim, per IP per UTC day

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

function cleanYear(value) {
  const n = Math.round(toNumber(value));
  return Number.isFinite(n) && n >= 1950 && n <= 2027 ? n : null;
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
      Math.min(2027, yearEstimate + 2),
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
    const ip =
      request.headers.get("cf-connecting-ip") ||
      (request.headers.get("x-forwarded-for") || "unknown").split(",")[0].trim();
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
  const declared = Number(request.headers.get("content-length"));
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES)
    return error("payload_too_large", 413);

  const body = new Uint8Array(await request.arrayBuffer());
  if (body.length > MAX_BODY_BYTES) return error("payload_too_large", 413);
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
  const declared = Number(request.headers.get("content-length"));
  if (Number.isFinite(declared) && declared > MAX_CLAIM_BODY_BYTES)
    return error("payload_too_large", 413);

  const body = new Uint8Array(await request.arrayBuffer());
  if (body.length > MAX_CLAIM_BODY_BYTES)
    return error("payload_too_large", 413);

  let payload;
  try {
    payload = JSON.parse(new TextDecoder().decode(body));
  } catch {
    return error("bad_input", 400);
  }
  if (!payload || typeof payload !== "object" || Array.isArray(payload))
    return error("bad_input", 400);

  const { make, model, device_id: deviceId } = payload;
  if (
    typeof make !== "string" || !make.trim() || make.trim().length > 80 ||
    typeof model !== "string" || !model.trim() || model.trim().length > 80 ||
    typeof deviceId !== "string" || !deviceId.trim() ||
    deviceId.trim().length > 128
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
    result = await env.DB.prepare(
      "INSERT OR IGNORE INTO claims (make_model, device_id, claimed_at) VALUES (?, ?, ?)"
    )
      .bind(`${normMake}|${normModel}`, deviceId.trim(), new Date().toISOString())
      .run();
  } catch {
    return error("claim_unavailable", 503);
  }
  const inserted = Boolean(result && result.meta && result.meta.changes === 1);
  return json({ world_first: inserted, make: normMake, model: normModel });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "access-control-allow-origin": "*",
          "access-control-allow-methods": "GET, POST, OPTIONS",
          "access-control-allow-headers": "content-type",
          "access-control-max-age": "86400",
        },
      });
    }

    if (url.pathname === "/health") {
      if (request.method !== "GET") return error("method_not_allowed", 405);
      return json({ ok: true, service: "grand-vault-api", ai_model: MODEL });
    }

    if (url.pathname === "/identify") {
      if (request.method !== "POST") return error("method_not_allowed", 405);
      return identify(request, env, ctx);
    }

    if (url.pathname === "/claim") {
      if (request.method !== "POST") return error("method_not_allowed", 405);
      return claim(request, env, ctx);
    }

    return error("not_found", 404);
  },
};
