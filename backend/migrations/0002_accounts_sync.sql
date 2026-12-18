-- Grand Vault — optional accounts + garage backup/sync.
-- Apply remote (idempotent, safe to re-run):
--   npx wrangler d1 execute grand-vault --remote --file=migrations/0002_accounts_sync.sql
-- The Worker also creates these lazily (CREATE TABLE IF NOT EXISTS), so
-- deploying code before this migration is safe; run it anyway for clarity.
-- The existing claims table is untouched.
--
-- Privacy: passwords are PBKDF2-HMAC-SHA256 hashes with per-user salts.
-- Session tokens are stored only as SHA-256 hashes. Device links store a
-- hash of the device id, never the raw id. display_name carries the
-- player's Grand Vault alias. Garage backups are the app's own JSON blob.

CREATE TABLE IF NOT EXISTS users (
  id                  TEXT PRIMARY KEY,
  email               TEXT,    -- unique when present (index below)
  display_name        TEXT,    -- Grand Vault alias
  password_hash       TEXT,    -- email accounts only
  password_salt       TEXT,
  password_iterations INTEGER,
  apple_sub           TEXT,    -- Sign in with Apple subject, unique when present
  google_sub          TEXT,    -- Google subject, unique when present
  created_at          INTEGER NOT NULL,
  updated_at          INTEGER NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email
  ON users (email) WHERE email IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_apple_sub
  ON users (apple_sub) WHERE apple_sub IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub
  ON users (google_sub) WHERE google_sub IS NOT NULL;

CREATE TABLE IF NOT EXISTS sessions (
  token_hash  TEXT PRIMARY KEY, -- SHA-256 of the bearer token
  user_id     TEXT NOT NULL,
  device_hash TEXT,
  created_at  INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL,
  last_seen   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id);

CREATE TABLE IF NOT EXISTS user_devices (
  device_hash TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL,
  linked_at   INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_user_devices_user ON user_devices (user_id);

CREATE TABLE IF NOT EXISTS garage_backups (
  user_id      TEXT PRIMARY KEY,
  garage_json  TEXT NOT NULL,   -- the app's garage JSON, stored as sent
  alias        TEXT,
  garage_value REAL NOT NULL DEFAULT 0,
  scan_count   INTEGER NOT NULL DEFAULT 0,
  updated_at   INTEGER NOT NULL
);
