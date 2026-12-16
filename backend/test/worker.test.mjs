// Grand Vault backend tests — no Cloudflare account needed.
// env.AI is stubbed; the Cache API rate limiter is faked where tested.
import { test } from "node:test";
import assert from "node:assert/strict";
import worker, { mapCategory, parseModelJson, sanitize } from "../src/index.js";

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
