// Grand Vault backend tests — no Cloudflare account needed.
// env.AI is stubbed, env.DB is an in-memory D1-shaped fake, and the Cache
// API rate limiter is faked where tested.
import { test } from "node:test";
import assert from "node:assert/strict";
import worker, {
  mapCategory,
  normalizeClaimPart,
  parseModelJson,
  sanitize,
} from "../src/index.js";

// Minimal JPEG-magic bytes (sniffer only checks the header).
const jpeg = new Uint8Array(2048).fill(7);
jpeg.set([0xff, 0xd8, 0xff, 0xe0], 0);
const jpegB64 = Buffer.from(jpeg).toString("base64");

const MODEL_JSON = {
  is_real_vehicle: true,
  make: "Toyota",
  model: "RAV4",
  year_estimate: 2021,
  year_range: [2019, 2023],
  trim: "XLE",
  body_category: "crossover SUV",
  color: "silver",
  value_usd_estimate: 26500,
  confidence: 0.82,
};

function envWith(reply) {
  return {
    RATE_LIMIT_PER_DAY: "30",
    AI: { run: async () => ({ response: reply }) },
  };
}

function post(body, headers = {}) {
  return new Request("https://x.test/identify", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body,
  });
}

test("health reports service and ai_model", async () => {
  const res = await worker.fetch(
    new Request("https://x.test/health"),
    envWith(""),
    {}
  );
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(body.service, "grand-vault-api");
  assert.match(body.ai_model, /llama-3\.2-11b-vision/);
});

test("identify via base64 JSON returns the exact contract", async () => {
  const res = await worker.fetch(
    post(JSON.stringify({ image_base64: jpegB64 })),
    envWith("```json\n" + JSON.stringify(MODEL_JSON) + "\n```"),
    {}
  );
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.deepEqual(Object.keys(body).sort(), [
    "ai_model", "body_category", "color", "confidence", "is_real_vehicle",
    "make", "model", "source", "trim", "value_usd_estimate",
    "year_estimate", "year_range",
  ]);
  assert.equal(body.make, "Toyota");
  assert.equal(body.model, "RAV4"); // vehicle model, not the AI model
  assert.match(body.ai_model, /llama/);
  assert.equal(body.body_category, "SUVs"); // mapped onto the app list
  assert.equal(body.source, "workers-ai");
  assert.deepEqual(body.year_range, [2019, 2023]);
});

test("identify accepts a raw image/jpeg body", async () => {
  const res = await worker.fetch(
    new Request("https://x.test/identify", {
      method: "POST",
      headers: { "content-type": "image/jpeg" },
      body: jpeg,
    }),
    envWith(JSON.stringify(MODEL_JSON)),
    {}
  );
  assert.equal(res.status, 200);
  assert.equal((await res.json()).make, "Toyota");
});

test("bad input is 400, oversized is 413, unknown route is 404", async () => {
  const env = envWith(JSON.stringify(MODEL_JSON));
  for (const bad of ["not json", "{}", JSON.stringify({ image_base64: "!!!" }),
                     JSON.stringify({ image_base64: Buffer.from("hello world, not an image at all........").toString("base64") })]) {
    const res = await worker.fetch(post(bad), env, {});
    assert.equal(res.status, 400, bad);
    assert.equal((await res.json()).error, "bad_input");
  }
  const big = await worker.fetch(
    post(JSON.stringify({ image_base64: "A".repeat(2 * 1024 * 1024 + 10) })),
    env, {}
  );
  assert.equal(big.status, 413);
  const missing = await worker.fetch(new Request("https://x.test/nope"), env, {});
  assert.equal(missing.status, 404);
});

test("AI failure / unparseable reply is 502", async () => {
  const garbage = await worker.fetch(
    post(JSON.stringify({ image_base64: jpegB64 })),
    envWith("I cannot tell what this is."),
    {}
  );
  assert.equal(garbage.status, 502);

  const throwing = {
    RATE_LIMIT_PER_DAY: "30",
    AI: { run: async () => { throw new Error("upstream down"); } },
  };
  const res = await worker.fetch(
    post(JSON.stringify({ image_base64: jpegB64 })), throwing, {}
  );
  assert.equal(res.status, 502);
});

test("rate limit: 429 once the daily counter is full", async () => {
  const store = new Map();
  globalThis.caches = {
    default: {
      match: async (req) => {
        const v = store.get(req.url);
        return v === undefined ? undefined : new Response(v);
      },
      put: async (req, res) => store.set(req.url, await res.text()),
    },
  };
  try {
    const env = { ...envWith(JSON.stringify(MODEL_JSON)), RATE_LIMIT_PER_DAY: "2" };
    const call = () =>
      worker.fetch(
        post(JSON.stringify({ image_base64: jpegB64 }),
             { "cf-connecting-ip": "203.0.113.9" }),
        env, {}
      );
    assert.equal((await call()).status, 200);
    assert.equal((await call()).status, 200);
    const third = await call();
    assert.equal(third.status, 429);
    assert.equal((await third.json()).error, "rate_limited");
  } finally {
    delete globalThis.caches;
  }
});

test("category mapping covers the app list and synonyms", () => {
  assert.equal(mapCategory("SUVs"), "SUVs");
  assert.equal(mapCategory("police interceptor"), "Emergency");
  assert.equal(mapCategory("pickup truck"), "Utility");
  assert.equal(mapCategory("supercar"), "Super");
  assert.equal(mapCategory("muscle car"), "Muscle");
  assert.equal(mapCategory("hatchback"), "Compacts");
  assert.equal(mapCategory("minivan"), "Vans");
  assert.equal(mapCategory("motorcycle"), "Motorcycles");
  assert.equal(mapCategory("something weird"), "Other");
  assert.equal(mapCategory(""), "Other");
});

test("sanitize clamps and nulls out-of-range fields", () => {
  const out = sanitize({
    is_real_vehicle: "true",
    make: "  Ford  ",
    model: "F-150",
    year_estimate: 1800,
    year_range: "nope",
    body_category: "truck",
    value_usd_estimate: "$99,000,000",
    confidence: 87,
  });
  assert.equal(out.is_real_vehicle, true);
  assert.equal(out.make, "Ford");
  assert.equal(out.year_estimate, null);
  assert.equal(out.year_range, null);
  assert.equal(out.body_category, "Utility");
  assert.equal(out.value_usd_estimate, 5_000_000);
  assert.equal(out.confidence, 0.87);

  const toy = sanitize({ is_real_vehicle: false, value_usd_estimate: 5000 });
  assert.equal(toy.value_usd_estimate, null); // no value for non-real vehicles
});

test("parseModelJson survives fences and prose", () => {
  assert.deepEqual(parseModelJson('Here you go: {"a":1} hope that helps'), { a: 1 });
  assert.equal(parseModelJson("no json here"), null);
  assert.equal(parseModelJson(null), null);
});

// ------------------------------------------------------------- /claim ----

// In-memory D1 fake honouring INSERT OR IGNORE on the make_model PK:
// meta.changes is 1 only when the row was actually inserted.
function fakeDb() {
  const rows = new Map();
  return {
    rows,
    prepare(sql) {
      assert.match(sql, /INSERT OR IGNORE INTO claims/);
      return {
        bind(makeModel, deviceId, claimedAt) {
          return {
            run: async () => {
              if (rows.has(makeModel)) return { meta: { changes: 0 } };
              rows.set(makeModel, { device_id: deviceId, claimed_at: claimedAt });
              return { meta: { changes: 1 } };
            },
          };
        },
      };
    },
  };
}

function claimPost(body, headers = {}) {
  return new Request("https://x.test/claim", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

test("claim: first claim is world_first, repeats and self-reclaims are not", async () => {
  const env = { ...envWith(""), DB: fakeDb() };
  const first = await worker.fetch(
    claimPost({ make: "Toyota", model: "RAV4", device_id: "dev-1" }), env, {});
  assert.equal(first.status, 200);
  assert.deepEqual(await first.json(),
    { world_first: true, make: "toyota", model: "rav4" });

  // Same device re-claiming: still false — true happens once, globally.
  const again = await worker.fetch(
    claimPost({ make: "Toyota", model: "RAV4", device_id: "dev-1" }), env, {});
  assert.equal((await again.json()).world_first, false);

  // Another device, same car: false.
  const other = await worker.fetch(
    claimPost({ make: "Toyota", model: "RAV4", device_id: "dev-2" }), env, {});
  assert.equal((await other.json()).world_first, false);

  // Different model: a fresh world first.
  const different = await worker.fetch(
    claimPost({ make: "Toyota", model: "Corolla", device_id: "dev-2" }), env, {});
  assert.deepEqual(await different.json(),
    { world_first: true, make: "toyota", model: "corolla" });
});

test("claim normalization: case, spacing and punctuation variants collide", async () => {
  assert.equal(normalizeClaimPart("  Mercedes-Benz "), "mercedes benz");
  assert.equal(normalizeClaimPart("F-150"), "f 150");
  assert.equal(normalizeClaimPart("Land   Cruiser"), "land cruiser");
  const env = { ...envWith(""), DB: fakeDb() };
  const a = await worker.fetch(
    claimPost({ make: "Mercedes-Benz", model: "G-Class", device_id: "d1" }), env, {});
  assert.deepEqual(await a.json(),
    { world_first: true, make: "mercedes benz", model: "g class" });
  const b = await worker.fetch(
    claimPost({ make: " MERCEDES  BENZ ", model: "g class", device_id: "d2" }), env, {});
  assert.equal((await b.json()).world_first, false);
});

test("claim validation: bad input is 400, wrong method 405, missing DB 503", async () => {
  const env = { ...envWith(""), DB: fakeDb() };
  const bad = [
    "not json",
    "{}",
    "[]",
    JSON.stringify({ make: "", model: "RAV4", device_id: "d" }),
    JSON.stringify({ make: "   ", model: "RAV4", device_id: "d" }),
    JSON.stringify({ make: "Toyota", model: "RAV4" }), // no device_id
    JSON.stringify({ make: "Toyota", model: "RAV4", device_id: "" }),
    JSON.stringify({ make: 42, model: "RAV4", device_id: "d" }),
    JSON.stringify({ make: "x".repeat(81), model: "RAV4", device_id: "d" }),
    JSON.stringify({ make: "Toyota", model: "x".repeat(81), device_id: "d" }),
    JSON.stringify({ make: "Toyota", model: "RAV4", device_id: "x".repeat(129) }),
    JSON.stringify({ make: "!!!", model: "RAV4", device_id: "d" }), // normalizes empty
  ];
  for (const body of bad) {
    const res = await worker.fetch(claimPost(body), env, {});
    assert.equal(res.status, 400, body);
    assert.equal((await res.json()).error, "bad_input");
  }
  const get = await worker.fetch(new Request("https://x.test/claim"), env, {});
  assert.equal(get.status, 405);
  const noDb = await worker.fetch(
    claimPost({ make: "Toyota", model: "RAV4", device_id: "d" }),
    envWith(""), {});
  assert.equal(noDb.status, 503);
});

test("claim rate limit: 429 once the daily claim counter is full", async () => {
  const store = new Map();
  globalThis.caches = {
    default: {
      match: async (req) => {
        const v = store.get(req.url);
        return v === undefined ? undefined : new Response(v);
      },
      put: async (req, res) => store.set(req.url, await res.text()),
    },
  };
  try {
    const env = { ...envWith(""), DB: fakeDb(), CLAIM_RATE_LIMIT_PER_DAY: "2" };
    const call = (model) =>
      worker.fetch(
        claimPost({ make: "Ford", model, device_id: "d" },
                  { "cf-connecting-ip": "203.0.113.10" }),
        env, {});
    assert.equal((await call("F-150")).status, 200);
    assert.equal((await call("Mustang")).status, 200);
    const third = await call("Bronco");
    assert.equal(third.status, 429);
    assert.equal((await third.json()).error, "rate_limited");
  } finally {
    delete globalThis.caches;
  }
});
