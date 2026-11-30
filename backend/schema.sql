PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, email TEXT UNIQUE NOT NULL, name TEXT NOT NULL,
 password TEXT NOT NULL, verified INTEGER NOT NULL DEFAULT 0,
 preferences TEXT NOT NULL DEFAULT '{}'
);
CREATE TABLE IF NOT EXISTS sessions (
 digest TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id), expires REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_user_expiry ON sessions(user_id,expires);
CREATE INDEX IF NOT EXISTS sessions_expiry ON sessions(expires);
CREATE TABLE IF NOT EXISTS session_details (
 id TEXT PRIMARY KEY, session_digest TEXT NOT NULL UNIQUE REFERENCES sessions(digest) ON DELETE CASCADE,
 label TEXT NOT NULL, created_at REAL
);
CREATE TABLE IF NOT EXISTS email_tokens (
 digest TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 kind TEXT NOT NULL, expires REAL NOT NULL, used INTEGER NOT NULL DEFAULT 0,
 otp_nonce BLOB, failed_attempts INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS email_tokens_user_kind ON email_tokens(user_id,kind,used,expires);
CREATE TABLE IF NOT EXISTS email_jobs (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 kind TEXT NOT NULL CHECK(kind IN ('verify','reset')),
 token_digest TEXT NOT NULL REFERENCES email_tokens(digest), nonce BLOB,
 status TEXT NOT NULL CHECK(status IN ('queued','sending','retrying','smtp_accepted','test_only','failed','cancelled')),
 attempts INTEGER NOT NULL DEFAULT 0, next_attempt REAL NOT NULL,
 leased_until REAL NOT NULL DEFAULT 0, lease_owner TEXT,
 created_at REAL NOT NULL, last_error TEXT
);
CREATE INDEX IF NOT EXISTS email_jobs_due ON email_jobs(status,next_attempt,leased_until);
CREATE TABLE IF NOT EXISTS notes (
 id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES users(id),
 title TEXT NOT NULL, content TEXT NOT NULL, revision INTEGER NOT NULL,
 updated_at TEXT NOT NULL, pinned_at TEXT, labels TEXT NOT NULL DEFAULT '[]',
 password TEXT, protection_version INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS shares (
 note_id TEXT NOT NULL REFERENCES notes(id), user_id TEXT NOT NULL REFERENCES users(id),
 role TEXT NOT NULL CHECK(role IN ('viewer','editor')), shared_at TEXT NOT NULL, seen_at TEXT NULL,
 PRIMARY KEY(note_id,user_id)
);
CREATE TABLE IF NOT EXISTS edit_requests (
 id TEXT NOT NULL UNIQUE, note_id TEXT NOT NULL, user_id TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('pending','denied')),
 PRIMARY KEY(note_id,user_id),
 FOREIGN KEY(note_id,user_id) REFERENCES shares(note_id,user_id) ON DELETE CASCADE
);
CREATE TRIGGER IF NOT EXISTS clear_edit_request_on_role_change AFTER UPDATE OF role ON shares
WHEN OLD.role != NEW.role BEGIN
 DELETE FROM edit_requests WHERE note_id=NEW.note_id AND user_id=NEW.user_id;
END;
CREATE TABLE IF NOT EXISTS grants (
 session_digest TEXT NOT NULL REFERENCES sessions(digest) ON DELETE CASCADE,
 note_id TEXT NOT NULL REFERENCES notes(id), version INTEGER NOT NULL, expires REAL NOT NULL,
 PRIMARY KEY(session_digest,note_id)
);
CREATE TABLE IF NOT EXISTS operations (
 user_id TEXT NOT NULL REFERENCES users(id), op_id TEXT NOT NULL,
 fingerprint TEXT NOT NULL, result TEXT NOT NULL, PRIMARY KEY(user_id,op_id)
);
CREATE TABLE IF NOT EXISTS attempts (
 scope TEXT PRIMARY KEY, failures INTEGER NOT NULL, blocked_until REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS notes_owner ON notes(owner_id,deleted);
CREATE TABLE IF NOT EXISTS preference_operations (
 user_id TEXT NOT NULL REFERENCES users(id), op_id TEXT NOT NULL,
 fingerprint TEXT NOT NULL, PRIMARY KEY(user_id,op_id)
);
CREATE INDEX IF NOT EXISTS shares_user ON shares(user_id);
CREATE TABLE IF NOT EXISTS attachments (
 id TEXT PRIMARY KEY, note_id TEXT NOT NULL REFERENCES notes(id),
 created_by TEXT NOT NULL REFERENCES users(id), name TEXT NOT NULL, kind TEXT NOT NULL,
 media_type TEXT NOT NULL, size INTEGER NOT NULL, created_at TEXT NOT NULL,
 fingerprint TEXT NOT NULL, data BLOB, deleted INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS attachments_note ON attachments(note_id,deleted);
CREATE TABLE IF NOT EXISTS share_versions (
 note_id TEXT PRIMARY KEY REFERENCES notes(id) ON DELETE CASCADE, revision INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS share_operations (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, op_id TEXT NOT NULL, fingerprint TEXT NOT NULL,
 PRIMARY KEY(user_id,op_id)
);
CREATE TABLE IF NOT EXISTS ai_budgets (
 scope TEXT NOT NULL, bucket INTEGER NOT NULL, count INTEGER NOT NULL,
 PRIMARY KEY(scope,bucket)
);
