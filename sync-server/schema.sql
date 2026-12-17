-- One row per sync code. The server only ever sees an id derived from the code and an encrypted blob.
-- The server runs this itself on first use (functions/api/sync/[id].js); kept here for reference.
CREATE TABLE IF NOT EXISTS boxes (
  id TEXT PRIMARY KEY,         -- 64 hex characters, derived from the sync code on the device
  version INTEGER NOT NULL,    -- bumped on every write; devices send it back to avoid overwriting each other
  data BLOB NOT NULL,          -- AES-GCM ciphertext; the key never leaves the devices
  updated INTEGER NOT NULL     -- milliseconds since 1970, for removing boxes nobody has used in two years
);
