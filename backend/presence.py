"""Short-lived editor presence. Every read checks note access and live grants."""
import time
from uuid import UUID

from fastapi import Depends, HTTPException, Response


def initialize_presence(conn):
    conn.execute('''CREATE TABLE IF NOT EXISTS note_editors (
        note_id TEXT NOT NULL REFERENCES notes(id), session_digest TEXT NOT NULL
        REFERENCES sessions(digest) ON DELETE CASCADE, instance TEXT NOT NULL,
        expires REAL NOT NULL, PRIMARY KEY(note_id, session_digest, instance))''')
    conn.execute('CREATE INDEX IF NOT EXISTS note_editors_expiry ON note_editors(expires)')


def install_presence_routes(app, db, authenticate, access):
    # Check the peer's current role and grant too: a stale heartbeat must
    # disappear immediately after revocation, downgrade, relock or logout.
    members = '''FROM note_editors e JOIN notes n ON n.id=e.note_id
        JOIN sessions s ON s.digest=e.session_digest JOIN users u ON u.id=s.user_id
        LEFT JOIN shares sh ON sh.note_id=n.id AND sh.user_id=u.id
        LEFT JOIN avatars a ON a.user_id=u.id
        WHERE n.id=? AND e.expires>? AND s.expires>?
        AND (u.id=n.owner_id OR sh.role='editor')
        AND (n.password IS NULL OR EXISTS (SELECT 1 FROM grants g
             WHERE g.session_digest=s.digest AND g.note_id=n.id
             AND g.version=n.protection_version AND g.expires>?))'''

    @app.post('/notes/{note_id}/editors/{instance}')
    def heartbeat(note_id: str, instance: UUID, identity=Depends(authenticate)):
        now = time.time()
        with db() as conn:
            access(conn, note_id, identity, 'edit')
            if not conn.execute('SELECT 1 FROM shares WHERE note_id=? LIMIT 1', (note_id,)).fetchone():
                return []
            conn.execute('DELETE FROM note_editors WHERE expires<=?', (now,))
            conn.execute('INSERT OR REPLACE INTO note_editors VALUES (?,?,?,?)',
                         (note_id, identity[1], str(instance), now + 15))
            return [dict(row) for row in conn.execute(
                'SELECT DISTINCT u.id,u.name,CASE WHEN a.data IS NOT NULL THEN a.revision END AS avatar_revision '
                + members + ' ORDER BY u.name,u.id', (note_id, now, now, now))]

    @app.delete('/notes/{note_id}/editors/{instance}')
    def leave(note_id: str, instance: UUID, identity=Depends(authenticate)):
        with db() as conn:
            conn.execute('DELETE FROM note_editors WHERE note_id=? AND session_digest=? AND instance=?',
                         (note_id, identity[1], str(instance)))
        return {'ok': True}

    @app.get('/notes/{note_id}/editor-avatars/{user_id}/{revision}')
    def avatar(note_id: str, user_id: str, revision: int, identity=Depends(authenticate)):
        now = time.time()
        with db() as conn:
            access(conn, note_id, identity, 'edit')
            row = conn.execute('SELECT a.data ' + members + ' AND u.id=? AND a.revision=? LIMIT 1',
                               (note_id, now, now, now, user_id, revision)).fetchone()
            if not row or row['data'] is None:
                raise HTTPException(404, 'Avatar unavailable')
            return Response(row['data'], media_type='image/png')
