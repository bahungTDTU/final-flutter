"""Owner-only share catalogue, atomic batches and revision/idempotency independent of notes."""
import hashlib
import json
from typing import Literal
from uuid import uuid4

from fastapi import Depends, HTTPException, Response
from pydantic import BaseModel, ConfigDict, Field, model_validator

from backend.email_delivery import valid_email


class Recipient(BaseModel):
    model_config = ConfigDict(extra='forbid', strict=True)
    email: str = Field(min_length=1, max_length=254)
    role: str = Field(pattern='^(viewer|editor)$')


class EditRequest(BaseModel):
    model_config = ConfigDict(extra='forbid')
    previous_id: str | None = None


class ShareOperation(BaseModel):
    model_config = ConfigDict(extra='forbid', strict=True)
    op_id: str = Field(min_length=1, max_length=80)
    base_revision: int = Field(ge=0)
    action: str = Field(pattern='^(add|role|revoke)$')
    recipients: list[Recipient] = Field(default_factory=list, max_length=20)
    user_id: str | None = Field(default=None, min_length=1, max_length=80)
    role: str | None = Field(default=None, pattern='^(viewer|editor)$')

    @model_validator(mode='after')
    def shape(self):
        if self.action == 'add':
            if not self.recipients or self.user_id is not None or self.role is not None:
                raise ValueError('Add requires recipients only')
        elif self.recipients or self.user_id is None or (self.action == 'role') != (self.role is not None):
            raise ValueError('Role/revoke requires user_id and only role changes require role')
        return self


def share_revision(conn, note_id):
    row = conn.execute('SELECT revision FROM share_versions WHERE note_id=?', (note_id,)).fetchone()
    return row['revision'] if row else 0


def touch_shares(conn, note_id):
    conn.execute('INSERT INTO share_versions VALUES (?,1) ON CONFLICT(note_id) DO UPDATE SET revision=revision+1', (note_id,))


def migrate_share_notifications(conn):
    if 'seen_at' not in {row[1] for row in conn.execute('PRAGMA table_info(shares)')}:
        conn.execute('ALTER TABLE shares ADD COLUMN seen_at TEXT NULL')
        conn.execute('UPDATE shares SET seen_at=shared_at')


def share_catalogue(conn, note_id):
    rows = conn.execute('SELECT u.id AS user_id,u.name,u.email,s.role,s.shared_at FROM shares s '
                        'JOIN users u ON u.id=s.user_id WHERE s.note_id=? ORDER BY s.shared_at,u.id', (note_id,)).fetchall()
    return {'revision': share_revision(conn, note_id), 'recipients': [dict(row) for row in rows]}


def shared_metadata(conn, note, role):
    if role == 'owner':
        return {'shared_count': conn.execute('SELECT COUNT(*) FROM shares WHERE note_id=?', (note['id'],)).fetchone()[0]}
    owner = conn.execute('SELECT id,name,email FROM users WHERE id=?', (note['owner_id'],)).fetchone()
    # Caller supplies the recipient's own timestamp separately, never all recipients.
    return {'shared_by': dict(owner)}


def install_share_routes(app, db, authenticate, access, now, validate_session):
    @app.get('/me/edit-requests')
    def edit_notifications(response: Response, identity=Depends(authenticate)):
        response.headers['Cache-Control'] = 'private, no-store'
        with db() as conn:
            validate_session(conn, identity)
            # Offer the owner one request per note at a time. Identity and note
            # content are fetched only after the note's own access check.
            rows = conn.execute(
                "SELECT r.note_id, r.id, r.status FROM edit_requests r JOIN notes n ON n.id=r.note_id "
                "WHERE n.deleted=0 AND r.user_id=? UNION ALL "
                "SELECT r.note_id, MIN(r.id), 'review' FROM edit_requests r JOIN notes n ON n.id=r.note_id "
                "WHERE n.owner_id=? AND n.deleted=0 AND r.status='pending' GROUP BY r.note_id",
                (identity[0], identity[0]))
            return [dict(row) for row in rows]

    @app.post('/notes/{note_id}/edit-requests')
    def request_edit(note_id: str, body: EditRequest, identity=Depends(authenticate)):
        with db() as conn:
            _, role = access(conn, note_id, identity)
            if role != 'viewer':
                raise HTTPException(403, 'Viewer permission required')
            key = (note_id, identity[0])
            old = conn.execute('SELECT id,status FROM edit_requests WHERE note_id=? AND user_id=?', key).fetchone()
            if old and (old['status'] == 'pending' or body.previous_id != old['id']):
                return dict(old)
            request_id = str(uuid4())
            conn.execute("INSERT INTO edit_requests(note_id,user_id,id,status) VALUES (?,?,?,'pending') "
                         "ON CONFLICT(note_id,user_id) DO UPDATE SET id=excluded.id,status='pending'", (*key, request_id))
            return {'id': request_id, 'status': 'pending'}

    @app.get('/notes/{note_id}/edit-requests/{request_id}')
    def requester(note_id: str, request_id: str, response: Response, identity=Depends(authenticate)):
        response.headers['Cache-Control'] = 'private, no-store'
        with db() as conn:
            access(conn, note_id, identity, 'owner')
            row = conn.execute("SELECT u.name,u.email FROM edit_requests r JOIN users u ON u.id=r.user_id "
                               "WHERE r.note_id=? AND r.id=? AND r.status='pending'", (note_id, request_id)).fetchone()
            if not row:
                raise HTTPException(404, 'Request unavailable')
            return dict(row)

    @app.post('/notes/{note_id}/edit-requests/{request_id}/{decision}')
    def decide_edit(note_id: str, request_id: str, decision: Literal['approve', 'deny'], identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, 'owner')
            row = conn.execute("SELECT user_id FROM edit_requests WHERE id=? AND note_id=? AND status='pending'",
                               (request_id, note_id)).fetchone()
            if not row:
                raise HTTPException(409, 'Request no longer pending')
            if decision == 'deny':
                conn.execute("UPDATE edit_requests SET status='denied' WHERE id=?", (request_id,))
            else:
                conn.execute("UPDATE shares SET role='editor',seen_at=NULL WHERE note_id=? AND user_id=? AND role='viewer'",
                             (note_id, row['user_id']))
                conn.execute('DELETE FROM grants WHERE note_id=? AND session_digest IN '
                             '(SELECT digest FROM sessions WHERE user_id=?)', (note_id, row['user_id']))
                touch_shares(conn, note_id)
            return {'ok': True}

    @app.get('/me/share-notifications')
    def notifications(identity=Depends(authenticate)):
        # No identities, timestamps or content, including for protected notes.
        with db() as conn:
            validate_session(conn, identity)
            return [{'note_id': row['note_id'], 'share_seen': bool(row['share_seen'])} for row in conn.execute(
                'SELECT s.note_id, s.seen_at IS NOT NULL AS share_seen FROM shares s '
                'JOIN notes n ON n.id=s.note_id WHERE s.user_id=? AND n.deleted=0',
                (identity[0],))]

    @app.post('/notes/{note_id}/shares/seen')
    def seen(note_id: str, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, unlocked=False)
            row = conn.execute(
                'SELECT 1 FROM shares s JOIN notes n ON n.id=s.note_id '
                'WHERE s.note_id=? AND s.user_id=? AND n.deleted=0 AND n.owner_id!=?',
                (note_id, identity[0], identity[0])).fetchone()
            if not row:
                raise HTTPException(404, 'Note not found')
            conn.execute('UPDATE shares SET seen_at=? WHERE note_id=? AND user_id=? AND seen_at IS NULL',
                         (now(), note_id, identity[0]))
            return {'ok': True}

    @app.get('/notes/{note_id}/shares')
    def listing(note_id: str, response: Response, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, 'owner')
            response.headers['Cache-Control'] = 'private, no-store'
            return share_catalogue(conn, note_id)

    @app.post('/notes/{note_id}/shares/sync')
    def mutate(note_id: str, body: ShareOperation, response: Response, identity=Depends(authenticate)):
        encoded = json.dumps({'note_id': note_id, **body.model_dump(exclude={'op_id'})}, sort_keys=True, ensure_ascii=False)
        fingerprint = hashlib.sha256(encoded.encode()).hexdigest()
        with db() as conn:
            access(conn, note_id, identity, 'owner')
            old = conn.execute('SELECT fingerprint FROM share_operations WHERE user_id=? AND op_id=?', (identity[0], body.op_id)).fetchone()
            response.headers['Cache-Control'] = 'private, no-store'
            if old:
                if old['fingerprint'] != fingerprint:
                    raise HTTPException(409, {'message': 'Operation ID reused', 'current': share_catalogue(conn, note_id)})
                return share_catalogue(conn, note_id)  # Never reapply a grant that was later revoked.
            if body.base_revision != share_revision(conn, note_id):
                raise HTTPException(409, {'message': 'Sharing changed; review current recipients', 'current': share_catalogue(conn, note_id)})
            targets = []
            if body.action == 'add':
                emails = [row.email.strip().lower() for row in body.recipients]
                if len(set(emails)) != len(emails) or not all(valid_email(email) for email in emails):
                    raise HTTPException(422, 'Invalid or duplicate recipient emails')
                count = conn.execute('SELECT COUNT(*) FROM shares WHERE note_id=?', (note_id,)).fetchone()[0]
                if count + len(emails) > 100:
                    raise HTTPException(422, 'Recipient limit is 100')
                for email, row in zip(emails, body.recipients):
                    user = conn.execute('SELECT id FROM users WHERE email=?', (email,)).fetchone()
                    if not user:
                        raise HTTPException(404, 'Recipient not registered')
                    if user['id'] == identity[0]:
                        raise HTTPException(422, 'Cannot share with yourself')
                    if conn.execute('SELECT 1 FROM shares WHERE note_id=? AND user_id=?', (note_id, user['id'])).fetchone():
                        raise HTTPException(409, {'message': 'Recipient already shared; use role change', 'current': share_catalogue(conn, note_id)})
                    targets.append((user['id'], row.role))
                stamp = now()
                for user_id, role in targets:
                    conn.execute('INSERT INTO shares (note_id,user_id,role,shared_at) VALUES (?,?,?,?)', (note_id, user_id, role, stamp))
            else:
                row = conn.execute('SELECT role FROM shares WHERE note_id=? AND user_id=?', (note_id, body.user_id)).fetchone()
                if body.action == 'role':
                    if not row:
                        raise HTTPException(409, {'message': 'Recipient was revoked', 'current': share_catalogue(conn, note_id)})
                    conn.execute('UPDATE shares SET seen_at=CASE WHEN role!=? THEN NULL ELSE seen_at END, '
                                 'role=? WHERE note_id=? AND user_id=?', (body.role, body.role, note_id, body.user_id))
                else:
                    conn.execute('DELETE FROM shares WHERE note_id=? AND user_id=?', (note_id, body.user_id))
                targets = [(body.user_id, body.role)]
            for user_id, _ in targets:
                conn.execute('DELETE FROM grants WHERE note_id=? AND session_digest IN (SELECT digest FROM sessions WHERE user_id=?)', (note_id, user_id))
            touch_shares(conn, note_id)
            conn.execute('INSERT INTO share_operations VALUES (?,?,?)', (identity[0], body.op_id, fingerprint))
            return share_catalogue(conn, note_id)
