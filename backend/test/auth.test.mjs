// Grand Vault accounts + garage sync tests — no Cloudflare account needed.
// env.DB is shimmed over node:sqlite running the real migrations, and the
// Apple/Google JWKS endpoints are stubbed with locally signed RS256 JWTs.
// Run from backend/:  npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { generateKeyPairSync, createSign } from "node:crypto";
import worker from "../src/index.js";

const here = dirname(fileURLToPath(import.meta.url));
const CLAIMS_SQL = readFileSync(join(here, "..", "migrations", "claims.sql"), "utf8");
const ACCOUNTS_SQL = readFileSync(
  join(here, "..", "migrations", "0002_accounts_sync.sql"), "utf8"
);

/** Minimal D1-shaped shim: prepare().bind().first()/all()/run(). */
class D1Shim {
  constructor() {
    this.db = new DatabaseSync(":memory:");
    this.db.exec(CLAIMS_SQL);
    this.db.exec(ACCOUNTS_SQL);
  }
  prepare(sql) {
    const stmt = this.db.prepare(sql);
    const wrap = (args) => ({
      first: async () => stmt.get(...args) ?? null,
      all: async () => ({ results: stmt.all(...args) }),
      run: async () => {
        const info = stmt.run(...args);
        return { success: true, meta: { changes: Number(info.changes) } };
      },
    });
    return { ...wrap([]), bind: (...args) => wrap(args) };
  }
}

function makeEnv() {
  return {
    DB: new D1Shim(),
    AI: { run: async () => ({ response: "{}" }) },
    DEVICE_SALT: "test-salt",
    GOOGLE_CLIENT_IDS: "", // not configured unless a test sets it
  };
}

let uuidCounter = 0;
function device() {
  uuidCounter += 1;
  return `00000000-0000-4000-8000-${String(uuidCounter).padStart(12, "0")}`;
}

async function call(env, method, path, { body, token, ip = "203.0.113.1" } = {}) {
  const req = new Request("https://x.test" + path, {
    method,
    headers: {
      "content-type": "application/json",
      "cf-connecting-ip": ip,
      ...(token ? { authorization: "Bearer " + token } : {}),
    },
    body: body === undefined ? undefined
      : typeof body === "string" ? body : JSON.stringify(body),
  });
  const res = await worker.fetch(req, env, {});
  return { status: res.status, json: await res.json() };
}

function makeJwtSigner(kid) {
  const { publicKey, privateKey } =
    generateKeyPairSync("rsa", { modulusLength: 2048 });
  const jwk = publicKey.export({ format: "jwk" });
  jwk.kid = kid;
  jwk.alg = "RS256";
  jwk.use = "sig";
  const b64 = (obj) => Buffer.from(JSON.stringify(obj)).toString("base64url");
  return {
    jwk,
    sign(claims) {
      const input = b64({ alg: "RS256", kid, typ: "JWT" }) + "." + b64(claims);
      const signature = createSign("RSA-SHA256").update(input).sign(privateKey);
      return input + "." + signature.toString("base64url");
    },
  };
}

const apple = makeJwtSigner("apple-test-kid");
const google = makeJwtSigner("google-test-kid");

function stubJwks() {
  const original = globalThis.fetch;
  const map = {
    "https://appleid.apple.com/auth/keys": [apple.jwk],
    "https://www.googleapis.com/oauth2/v3/certs": [google.jwk],
  };
  globalThis.fetch = async (url) => {
    const keys = map[String(url)];
    if (!keys) throw new Error("unexpected fetch " + url);
    return new Response(JSON.stringify({ keys }), {
      headers: { "content-type": "application/json" },
    });
  };
  return () => { globalThis.fetch = original; };
}

const expSoon = () => Math.floor(Date.now() / 1000) + 600;

test("email account: register, duplicate, wrong password, me, logout, delete", async () => {
  const env = makeEnv();
  const dev = device();

  // Register: alias is accepted and carried as displayName, device linked.
  let r = await call(env, "POST", "/auth/email/register", {
    body: {
      email: "Spotter@Example.com", password: "correct horse",
      device: dev, alias: "Vault Hunter",
    },
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.ok, true);
  assert.ok(r.json.token.length >= 32);
  assert.equal(r.json.user.email, "spotter@example.com");
  assert.equal(r.json.user.displayName, "Vault Hunter");
  assert.deepEqual(r.json.user.providers, ["email"]);
  assert.equal(r.json.user.linkedDevices, 1);
  assert.ok(r.json.user.id && r.json.user.createdAt);
  const token = r.json.token;

  // Password and session token are stored only as hashes.
  const userRow = env.DB.db.prepare("SELECT * FROM users").get();
  assert.ok(!JSON.stringify(userRow).includes("correct horse"));
  assert.ok(userRow.password_salt && userRow.password_iterations >= 100000);
  const sessionRow = env.DB.db.prepare("SELECT * FROM sessions").get();
  assert.match(sessionRow.token_hash, /^[0-9a-f]{64}$/);
  assert.notEqual(sessionRow.token_hash, token);
  const deviceRow = env.DB.db.prepare("SELECT * FROM user_devices").get();
  assert.match(deviceRow.device_hash, /^[0-9a-f]{64}$/);
  assert.notEqual(deviceRow.device_hash, dev);

  // Duplicate email, weak password, bad email.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "spotter@example.com", password: "another password" },
  });
  assert.equal(r.status, 409);
  assert.equal(r.json.error, "email_already_registered");
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "new@example.com", password: "short" },
  });
  assert.equal(r.status, 400);
  assert.equal(r.json.error, "invalid_email_or_password");
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "not-an-email", password: "long enough" },
  });
  assert.equal(r.status, 400);
  assert.equal(r.json.error, "invalid_email_or_password");

  // Wrong password and unknown email are the same error.
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "spotter@example.com", password: "wrong password" },
  });
  assert.equal(r.status, 401);
  assert.equal(r.json.error, "invalid_credentials");
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "nobody@example.com", password: "whatever123" },
  });
  assert.equal(r.status, 401);
  assert.equal(r.json.error, "invalid_credentials");

  // Login, me, link a second device.
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "spotter@example.com", password: "correct horse" },
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.json.user.providers, ["email"]);

  r = await call(env, "GET", "/auth/me", { token });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.email, "spotter@example.com");
  r = await call(env, "GET", "/auth/me");
  assert.equal(r.status, 401);
  assert.equal(r.json.error, "unauthorized");
  r = await call(env, "GET", "/auth/me", { token: "garbage-token" });
  assert.equal(r.status, 401);

  r = await call(env, "POST", "/auth/link-device", {
    body: { device: device() }, token,
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.user.linkedDevices, 2);

  // Logout kills that session.
  r = await call(env, "POST", "/auth/logout", { body: {}, token });
  assert.equal(r.status, 200);
  assert.equal(r.json.ok, true);
  r = await call(env, "GET", "/auth/me", { token });
  assert.equal(r.status, 401);

  // Delete removes user, sessions, device links and the garage backup.
  r = await call(env, "POST", "/auth/email/login", {
    body: { email: "spotter@example.com", password: "correct horse" },
  });
  const token2 = r.json.token;
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage: [{ make: "Toyota", model: "RAV4" }],
            garage_value: 26500, scan_count: 1 },
    token: token2,
  });
  assert.equal(r.status, 200);
  r = await call(env, "DELETE", "/auth/me", { token: token2 });
  assert.equal(r.status, 200);
  assert.equal(r.json.deleted, true);
  r = await call(env, "GET", "/auth/me", { token: token2 });
  assert.equal(r.status, 401);
  for (const table of ["users", "sessions", "user_devices", "garage_backups"]) {
    assert.equal(
      env.DB.db.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n, 0, table);
  }

  // The email is free to register again after deletion.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "spotter@example.com", password: "correct horse" },
  });
  assert.equal(r.status, 200);
});

test("garage sync: auth required, put/get round-trip, overwrite, validation", async () => {
  const env = makeEnv();

  let r = await call(env, "GET", "/sync/garage");
  assert.equal(r.status, 401);
  assert.equal(r.json.error, "unauthorized");
  r = await call(env, "PUT", "/sync/garage", { body: { garage: [] } });
  assert.equal(r.status, 401);
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage: [] }, token: "garbage-token",
  });
  assert.equal(r.status, 401);

  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "garage@example.com", password: "garage password",
            device: device() },
  });
  const token = r.json.token;

  // No backup yet: garage is null, not an error.
  r = await call(env, "GET", "/sync/garage", { token });
  assert.equal(r.status, 200);
  assert.equal(r.json.garage, null);
  assert.equal(r.json.scan_count, 0);

  const garage = {
    cars: [{ make: "Ford", model: "F-150", value: 40000 }],
    streak: 3,
  };
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage, alias: "Truck Fan", garage_value: 40000, scan_count: 1 },
    token,
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.ok, true);
  assert.equal(r.json.garage_value, 40000);
  assert.equal(r.json.scanCount, 1);
  assert.ok(r.json.updatedAt);

  r = await call(env, "GET", "/sync/garage", { token });
  assert.equal(r.status, 200);
  assert.deepEqual(r.json.garage, garage);
  assert.equal(r.json.alias, "Truck Fan");
  assert.equal(r.json.displayName, "Truck Fan");
  assert.equal(r.json.garageValue, 40000);
  assert.equal(r.json.scan_count, 1);

  // The alias from sync is reflected on the account.
  r = await call(env, "GET", "/auth/me", { token });
  assert.equal(r.json.user.displayName, "Truck Fan");

  // Overwrite replaces the blob; camelCase meta fields are accepted.
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage: [], garageValue: 0, scanCount: 0 }, token,
  });
  assert.equal(r.status, 200);
  r = await call(env, "GET", "/sync/garage", { token });
  assert.deepEqual(r.json.garage, []);
  assert.equal(r.json.alias, "Truck Fan", "alias kept when not resent");

  // Validation: missing garage, bad meta, oversized body, wrong method.
  r = await call(env, "PUT", "/sync/garage", { body: {}, token });
  assert.equal(r.status, 400);
  assert.equal(r.json.error, "bad_input");
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage: [], garage_value: -5 }, token,
  });
  assert.equal(r.status, 400);
  r = await call(env, "PUT", "/sync/garage", {
    body: { garage: [], scan_count: 1.5 }, token,
  });
  assert.equal(r.status, 400);
  r = await call(env, "PUT", "/sync/garage", {
    body: JSON.stringify({ garage: { pad: "x".repeat(2 * 1024 * 1024) } }),
    token,
  });
  assert.equal(r.status, 413);
  assert.equal(r.json.error, "payload_too_large");
  r = await call(env, "POST", "/sync/garage", { body: {}, token });
  assert.equal(r.status, 405);
});

test("apple sign-in verifies JWT, bundle audience, repeat sign-in is same user", async () => {
  const env = makeEnv();
  const restore = stubJwks();
  try {
    const dev = device();
    const identityToken = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.grandvault",
      sub: "apple-subject-1",
      email: "relay@privaterelay.appleid.com",
      email_verified: "true",
      exp: expSoon(),
    });
    let r = await call(env, "POST", "/auth/apple", {
      body: { identityToken, device: dev, displayName: "Apple Spotter" },
    });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.user.providers, ["apple"]);
    assert.equal(r.json.user.displayName, "Apple Spotter");
    assert.equal(r.json.user.linkedDevices, 1);
    const userId = r.json.user.id;

    r = await call(env, "POST", "/auth/apple", {
      body: { identityToken, device: dev },
    });
    assert.equal(r.status, 200);
    assert.equal(r.json.user.id, userId);

    // Wrong audience (another app's bundle id) and expired tokens fail.
    const badAud = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.onecountryleft",
      sub: "apple-subject-1", exp: expSoon(),
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: badAud } });
    assert.equal(r.status, 401);
    assert.equal(r.json.error, "invalid_apple_token");
    const expired = apple.sign({
      iss: "https://appleid.apple.com",
      aud: "com.abdulrahman.grandvault", sub: "x", exp: expSoon() - 7200,
    });
    r = await call(env, "POST", "/auth/apple", { body: { identityToken: expired } });
    assert.equal(r.status, 401);
  } finally {
    restore();
  }
});

test("google: not configured is 503, configured verifies and links by email", async () => {
  const env = makeEnv();
  let r = await call(env, "POST", "/auth/google", { body: { idToken: "x.y.z" } });
  assert.equal(r.status, 503);
  assert.equal(r.json.error, "google_not_configured");

  env.GOOGLE_CLIENT_IDS = "TODO_FILL_GOOGLE_CLIENT_IDS";
  r = await call(env, "POST", "/auth/google", { body: { idToken: "x.y.z" } });
  assert.equal(r.status, 503);
  assert.equal(r.json.error, "google_not_configured");

  // Existing email account with the same verified email gets linked.
  r = await call(env, "POST", "/auth/email/register", {
    body: { email: "player@gmail.com", password: "email password" },
  });
  const emailUserId = r.json.user.id;

  env.GOOGLE_CLIENT_ID = "test-ios-client"; // singular var also accepted
  delete env.GOOGLE_CLIENT_IDS;
  const restore = stubJwks();
  try {
    const idToken = google.sign({
      iss: "https://accounts.google.com",
      aud: "test-ios-client",
      sub: "google-subject-1",
      email: "player@gmail.com",
      email_verified: true,
      name: "Player One",
      exp: expSoon(),
    });
    r = await call(env, "POST", "/auth/google", {
      body: { idToken, device: device() },
    });
    assert.equal(r.status, 200);
    assert.equal(r.json.user.id, emailUserId, "linked to the email account");
    assert.deepEqual(r.json.user.providers, ["email", "google"]);
    assert.equal(r.json.user.linkedDevices, 1);

    const badAud = google.sign({
      iss: "https://accounts.google.com", aud: "someone-elses-client",
      sub: "google-subject-2", exp: expSoon(),
    });
    r = await call(env, "POST", "/auth/google", { body: { idToken: badAud } });
    assert.equal(r.status, 401);
    assert.equal(r.json.error, "invalid_google_token");
  } finally {
    restore();
  }
});

test("auth attempts are rate limited per IP (Cache API bucket)", async () => {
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
    const env = { ...makeEnv(), AUTH_RATE_LIMIT_PER_DAY: "2" };
    const attempt = (ip) => call(env, "POST", "/auth/email/login", {
      body: { email: "x@example.com", password: "whatever123" }, ip,
    });
    assert.equal((await attempt("198.51.100.7")).status, 401);
    assert.equal((await attempt("198.51.100.7")).status, 401);
    const third = await attempt("198.51.100.7");
    assert.equal(third.status, 429);
    assert.equal(third.json.error, "rate_limited");
    // A different IP has its own bucket.
    assert.equal((await attempt("198.51.100.8")).status, 401);
  } finally {
    delete globalThis.caches;
  }
});

test("claim stores a hashed device id, never the raw one", async () => {
  const env = makeEnv();
  const dev = device();
  const r = await call(env, "POST", "/claim", {
    body: { make: "Toyota", model: "RAV4", device_id: dev },
  });
  assert.equal(r.status, 200);
  assert.equal(r.json.world_first, true);
  const row = env.DB.db.prepare("SELECT * FROM claims").get();
  assert.match(row.device_id, /^[0-9a-f]{64}$/);
  assert.notEqual(row.device_id, dev);
});
