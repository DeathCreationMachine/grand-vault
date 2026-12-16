-- Grand Vault "World First" claim registry (D1 database: grand-vault).
-- One row per normalized make+model, ever: make_model is the primary key,
-- so INSERT OR IGNORE makes the first claim win atomically.
CREATE TABLE IF NOT EXISTS claims (
  make_model TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  claimed_at TEXT NOT NULL
);
