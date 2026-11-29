"""Local-first backend foundation. See docs/ARCHITECTURE.md."""
import hashlib
import json
import os
import secrets
import sqlite3
import time
from contextlib import contextmanager, asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal
from uuid import uuid4

from argon2 import PasswordHasher
from argon2.exceptions import VerificationError, InvalidHashError
from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, ConfigDict, model_validator, field_validator

from backend.email_delivery import delivery_from_environment, valid_email
from backend.email_queue import EmailQueue, migrate_email_tokens
from backend.avatars import install_avatar_routes
from backend.attachments import install_attachment_routes
from backend.sharing import install_share_routes, touch_shares, shared_metadata, migrate_share_notifications
from backend.realtime import install_tracking, install_realtime_routes
from backend.presence import initialize_presence, install_presence_routes
from backend.catalogue import migrate, install_label_routes, normalize_labels, note_labels
from backend.note_listing import list_visible_notes
from backend.ai import provider_from_environment, install_ai_routes
from backend.note_document import validate_content, plain_content
from backend.session_security import (install_session_catalogue, install_session_routes,
                                      record_session, failure_window, verify_account_password)

hasher = PasswordHasher()
bearer = HTTPBearer(auto_error=False)


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def now():
    return datetime.now(timezone.utc).isoformat()


def check_password(encoded, password):
    try:
        return hasher.verify(encoded, password)
    except (VerificationError, InvalidHashError):
        return False


class Registration(BaseModel):
    email: str = Field(max_length=254)
    name: str = Field(min_length=1, max_length=100)
    password: str = Field(min_length=10, max_length=128)
    confirmation: str = Field(max_length=128)


class Login(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)


class EmailRequest(BaseModel):
    email: str = Field(max_length=254)


class TokenRequest(BaseModel):
    token: str = Field(min_length=1, max_length=128)
    email: str = Field(default='', max_length=254)


class ResetRequest(TokenRequest):
    password: str = Field(min_length=10, max_length=128)
    confirmation: str = Field(max_length=128)


class ChangePassword(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    password: str = Field(min_length=10, max_length=128)
    confirmation: str = Field(max_length=128)


class ProfileUpdate(BaseModel):
    name: str = Field(min_length=1, max_length=100)


PaletteId = Literal['atelier', 'ocean', 'iris', 'rose', 'amber', 'forest', 'reef', 'solstice', 'aurora', 'lagoon']


class Preferences(BaseModel):
    grid: bool = True
    dark: bool = False
    font_size: float = Field(default=16, ge=14, le=24)
    locale: Literal['vi', 'en'] = 'vi'
    palette: PaletteId = 'atelier'


class PreferenceOperation(BaseModel):
    model_config = ConfigDict(extra='forbid', strict=True)
    op_id: str = Field(min_length=1, max_length=80)
    grid: bool | None = None
    dark: bool | None = None
    font_size: float | None = Field(default=None, ge=14, le=24)
    locale: Literal['vi', 'en'] | None = None
    palette: PaletteId | None = None

    @model_validator(mode='after')
    def valid_patch(self):
        changes = self.model_dump(exclude_unset=True, exclude={'op_id'})
        if not changes or any(value is None for value in changes.values()):
            raise ValueError('At least one non-null preference is required')
        return self


class Operation(BaseModel):
    op_id: str = Field(min_length=1, max_length=80)
    note_id: str = Field(min_length=1, max_length=80)
    base_revision: int = Field(ge=0)
    kind: str = Field(pattern='^(upsert|delete)$')
    title: str = Field(default='', max_length=200)
    content: str = Field(default='', max_length=100000)
    pinned_at: str | None = None
    labels: list[str] = Field(default_factory=list, max_length=30)
    labels_format: str = Field(default='legacy', pattern='^(legacy|ids)$')

    @field_validator('content')
    @classmethod
    def valid_content(cls, value):
        return validate_content(value)


class Protection(BaseModel):
    current_password: str = Field(default='', max_length=128)
    password: str | None = Field(default=None, min_length=10, max_length=128)
    confirmation: str | None = Field(default=None, max_length=128)


class Unlock(BaseModel):
    password: str = Field(min_length=1, max_length=128)
    include_note: bool = False
    foreground_session: bool = False


class Share(BaseModel):
    email: str
    role: str = Field(pattern='^(viewer|editor)$')


def create_app(db_path=None, *, email_delivery=None, ai_provider=None, start_email_worker=True):
    database = str(db_path or os.environ.get('NOTETOGETHER_DB', 'backend/state/app.sqlite3'))
    Path(database).parent.mkdir(parents=True, exist_ok=True)

    @contextmanager
    def db():
        conn = sqlite3.connect(database, timeout=10)
        conn.row_factory = sqlite3.Row
        conn.execute('PRAGMA foreign_keys=ON')
        try:
            # Serialize authorization checks with mutations in this small single-DB service.
            conn.execute('BEGIN IMMEDIATE')
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    @contextmanager
    def read_db():
        conn = sqlite3.connect(database, timeout=10)
        conn.row_factory = sqlite3.Row
        try:
            conn.execute('PRAGMA query_only=ON')
            conn.execute('BEGIN')
            yield conn
        finally:
            conn.close()

    with db() as conn:
        conn.executescript(Path(__file__).with_name('schema.sql').read_text())
        conn.execute('BEGIN IMMEDIATE')
        migrate(conn)
        migrate_email_tokens(conn)
        migrate_share_notifications(conn)
        install_tracking(conn)
        initialize_presence(conn)
        install_session_catalogue(conn, digest)

    @asynccontextmanager
    async def lifespan(app):
        if start_email_worker:
            app.state.email_queue.start()
        try:
            yield
        finally:
            if start_email_worker:
                import anyio
                await anyio.to_thread.run_sync(app.state.email_queue.stop)

    app = FastAPI(title='NoteTogether', version='0.2.0', lifespan=lifespan)
    @app.exception_handler(RequestValidationError)
    async def invalid_request(request, error):
        # FastAPI's default validation response echoes `input`, including passwords
        # or the complete body for model validators. Keep useful field diagnostics only.
        return JSONResponse(status_code=422, content={'detail': [
            {key: value[key] for key in ('loc', 'msg', 'type')}
            for value in error.errors()]})

    app.state.database = database
    app.state.email_delivery = email_delivery if email_delivery is not None else delivery_from_environment(os.environ)
    app.state.email_queue = EmailQueue(db, app.state.email_delivery,
                                     os.environ.get('MAIL_OUTBOX_KEY_FILE') or database + '.mail-key')
    app.state.ai_provider = ai_provider if ai_provider is not None else provider_from_environment(os.environ)
    origins = [value.strip() for value in os.environ.get('WEB_ORIGINS', 'http://localhost:7357,http://127.0.0.1:7357').split(',')]
    app.add_middleware(CORSMiddleware,
        allow_origins=origins,
        allow_methods=['GET', 'POST', 'PATCH', 'DELETE'], allow_headers=['Authorization', 'Content-Type'],
        expose_headers=['Retry-After'])

    @app.middleware('http')
    async def private_responses(request, call_next):
        response = await call_next(request)
        response.headers['Cache-Control'] = 'private, no-store'
        response.headers['X-Content-Type-Options'] = 'nosniff'
        response.headers['Referrer-Policy'] = 'no-referrer'
        return response

    def authenticate(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)):
        if (not credentials or credentials.scheme.lower() != 'bearer'
                or len(credentials.credentials) > 512):
            raise HTTPException(401, 'Authentication required')
        session_digest = digest(credentials.credentials)
        with read_db() as conn:
            row = conn.execute('SELECT user_id FROM sessions WHERE digest=? AND expires>?',
                               (session_digest, time.time())).fetchone()
        if not row:
            raise HTTPException(401, 'Session expired')
        return row['user_id'], session_digest

    def validate_session(conn, identity):
        if not conn.execute('SELECT 1 FROM sessions WHERE digest=? AND user_id=? AND expires>?',
                            (identity[1], identity[0], time.time())).fetchone():
            raise HTTPException(401, 'Session expired')

    def profile(conn, user_id):
        row = conn.execute('SELECT * FROM users WHERE id=?', (user_id,)).fetchone()
        avatar = conn.execute('SELECT revision,data IS NOT NULL AS present FROM avatars WHERE user_id=?', (user_id,)).fetchone()
        return {'id': row['id'], 'email': row['email'], 'name': row['name'],
                'verified': bool(row['verified']), 'preferences': json.loads(row['preferences']),
                'avatar_revision': avatar['revision'] if avatar else 0, 'has_avatar': bool(avatar and avatar['present']), 'schema_version': 2}

    def session(conn, user_id, user_agent):
        token = secrets.token_urlsafe(32)
        conn.execute('INSERT INTO sessions VALUES (?,?,?)', (digest(token), user_id, time.time() + 86400))
        record_session(conn, digest(token), user_id, user_agent)
        return {'token': token, 'user': profile(conn, user_id)}

    def email_token(conn, user_id, kind):
        try:
            return app.state.email_queue.issue(conn, user_id, kind)
        except (OSError, ValueError):
            raise HTTPException(503, 'Email queue unavailable') from None

    def email_cooldown(conn, scope):
        attempt = conn.execute('SELECT blocked_until FROM attempts WHERE scope=?', (scope,)).fetchone()
        if attempt and attempt['blocked_until'] > time.time():
            raise HTTPException(429, 'Try again later')
        conn.execute('INSERT OR REPLACE INTO attempts VALUES (?,0,?)', (scope, time.time() + 60))

    def check_email_token(conn, body, kind, *, consume=True):
        return app.state.email_queue.check(conn, body.email.strip().lower(), kind,
                                           body.token.strip(), consume=consume)

    def access(conn, note_id, identity, mode='read', unlocked=True):
        validate_session(conn, identity)
        note = conn.execute('SELECT * FROM notes WHERE id=? AND deleted=0', (note_id,)).fetchone()
        if not note:
            raise HTTPException(404, 'Note unavailable')
        role = 'owner' if note['owner_id'] == identity[0] else None
        if not role:
            shared = conn.execute('SELECT role FROM shares WHERE note_id=? AND user_id=?',
                                  (note_id, identity[0])).fetchone()
            role = shared['role'] if shared else None
        if not role:
            raise HTTPException(404, 'Note unavailable')
        if mode == 'owner' and role != 'owner' or mode == 'edit' and role == 'viewer':
            raise HTTPException(403, 'Insufficient permission')
        if unlocked and note['password']:
            grant = conn.execute('SELECT 1 FROM grants WHERE session_digest=? AND note_id=? AND version=? AND expires>?',
                                 (identity[1], note_id, note['protection_version'], time.time())).fetchone()
            if not grant:
                raise HTTPException(423, 'Unlock required')
        return note, role

    def verify_note_password(conn, note, identity, password):
        # Keep the existing durable scope so old unlock cooldowns also protect
        # change/disable, across sessions of the same account. Callers must
        # commit a false result before returning 403, otherwise attempts vanish.
        scope = 'unlock:' + identity[0] + ':' + note['id']
        timestamp = time.time()
        attempt = conn.execute('SELECT * FROM attempts WHERE scope=?', (scope,)).fetchone()
        if attempt and attempt['blocked_until'] > timestamp:
            raise HTTPException(429, 'Try again later', headers={
                'Retry-After': str(max(1, int(attempt['blocked_until'] - timestamp) + 1))})
        valid = bool(note['password']) and check_password(note['password'], password)
        if valid:
            conn.execute('DELETE FROM attempts WHERE scope=?', (scope,))
        else:
            # An elapsed cooldown starts a fresh five-attempt window.
            failures = (attempt['failures'] if attempt and not attempt['blocked_until'] else 0) + 1
            conn.execute('INSERT OR REPLACE INTO attempts VALUES (?,?,?)',
                         (scope, failures, timestamp + 60 if failures >= 5 else 0))
        return valid

    def serialize(conn, note, role, identity=None):
        ids, names = note_labels(conn, note)
        result = {'id': note['id'], 'owner_id': note['owner_id'], 'title': note['title'],
                'content': note['content'], 'revision': note['revision'], 'updated_at': note['updated_at'],
                'pinned_at': note['pinned_at'], 'labels': ids, 'label_names': names,
                'locked': bool(note['password']), 'role': role, 'deleted': bool(note['deleted'])}
        result.update(shared_metadata(conn, note, role))
        if note['password']:
            result['protection_version'] = note['protection_version']
        if role != 'owner' and identity is not None:
            row = conn.execute('SELECT shared_at,seen_at FROM shares WHERE note_id=? AND user_id=?', (note['id'], identity[0])).fetchone()
            result['shared_at'] = row['shared_at'] if row else None
            result['share_seen'] = row['seen_at'] is not None if row else True
        return result

    @app.get('/health')
    def health():
        return {'status': 'ok', 'email_delivery': app.state.email_delivery.mode,
                'ai': 'configured' if app.state.ai_provider is not None else 'not_configured'}

    install_avatar_routes(app, db, authenticate, validate_session, profile)
    install_label_routes(app, db, authenticate, validate_session, digest)
    install_attachment_routes(app, db, authenticate, access, now)
    install_share_routes(app, db, authenticate, access, now, validate_session)
    install_realtime_routes(app, authenticate, origins)
    install_presence_routes(app, db, authenticate, access)
    install_ai_routes(app, db, authenticate, validate_session, access)
    install_session_routes(app, db, read_db, authenticate, validate_session, check_password)

    @app.post('/auth/register', status_code=201)
    def register(body: Registration, request: Request):
        email = body.email.strip().lower()
        if not valid_email(email) or not body.name.strip():
            raise HTTPException(422, 'Invalid email or display name')
        if body.password != body.confirmation:
            raise HTTPException(422, 'Passwords do not match')
        user_id = str(uuid4())
        with db() as conn:
            if conn.execute('SELECT 1 FROM users WHERE email=?', (email,)).fetchone():
                raise HTTPException(409, 'Account already exists')
            conn.execute('INSERT INTO users (id,email,name,password) VALUES (?,?,?,?)',
                         (user_id, email, body.name.strip(), hasher.hash(body.password)))
            code = email_token(conn, user_id, 'verify')
            email_cooldown(conn, 'verify:' + user_id)
            result = session(conn, user_id, request.headers.get('user-agent', ''))
        result['email_delivery'] = code
        return result

    @app.post('/auth/login')
    def login(body: Login, request: Request):
        scope = 'login:' + digest(body.email.strip().lower())
        with db() as conn:
            prior_failures = failure_window(conn, scope)
            user = conn.execute('SELECT * FROM users WHERE email=?', (body.email.strip().lower(),)).fetchone()
            valid = check_password(user['password'], body.password) if user else check_password(dummy_hash, body.password)
            if not user or not valid:
                failures = prior_failures + 1
                conn.execute('INSERT OR REPLACE INTO attempts VALUES (?,?,?)',
                             (scope, failures, time.time() + 60 if failures >= 5 else 0))
                # Return after commit so failed attempts survive the response.
                result = None
            else:
                conn.execute('DELETE FROM attempts WHERE scope=?', (scope,))
                result = session(conn, user['id'], request.headers.get('user-agent', ''))
        if result is None:
            raise HTTPException(401, 'Invalid email or password')
        return result

    dummy_hash = hasher.hash(secrets.token_urlsafe(32))

    @app.post('/auth/logout')
    def logout(identity=Depends(authenticate)):
        with db() as conn:
            conn.execute('DELETE FROM sessions WHERE digest=?', (identity[1],))
        return {'ok': True}

    @app.get('/me')
    def me(identity=Depends(authenticate)):
        with db() as conn:
            validate_session(conn, identity)
            return profile(conn, identity[0])

    @app.patch('/me')
    def update_profile(body: ProfileUpdate, identity=Depends(authenticate)):
        if not body.name.strip():
            raise HTTPException(422, 'Display name required')
        with db() as conn:
            validate_session(conn, identity)
            conn.execute('UPDATE users SET name=? WHERE id=?', (body.name.strip(), identity[0]))
            return profile(conn, identity[0])

    @app.patch('/me/preferences')
    def preferences(body: Preferences, identity=Depends(authenticate)):
        with db() as conn:
            validate_session(conn, identity)
            current = profile(conn, identity[0])['preferences']
            payload = body.model_dump(exclude={'locale', 'palette'})
            for field in ('locale', 'palette'):
                if field in body.model_fields_set:
                    payload[field] = getattr(body, field)
                elif field in current:
                    # Older clients must not reset newly added preferences.
                    payload[field] = current[field]
            conn.execute('UPDATE users SET preferences=? WHERE id=?', (json.dumps(payload), identity[0]))
            return profile(conn, identity[0])

    @app.post('/me/preferences/sync')
    def sync_preferences(body: PreferenceOperation, identity=Depends(authenticate)):
        # Per-field last server-accepted change wins. Retries cannot overwrite newer changes.
        patch = body.model_dump(exclude_unset=True, exclude={'op_id'})
        fingerprint = digest(json.dumps(patch, sort_keys=True))
        with db() as conn:
            validate_session(conn, identity)
            prior = conn.execute('SELECT fingerprint FROM preference_operations WHERE user_id=? AND op_id=?',
                                 (identity[0], body.op_id)).fetchone()
            if prior and prior['fingerprint'] != fingerprint:
                raise HTTPException(409, 'Preference operation ID reused with different data')
            if not prior:
                current = {'grid': True, 'dark': False, 'font_size': 16}
                current.update(profile(conn, identity[0])['preferences'])
                current.update(patch)
                conn.execute('UPDATE users SET preferences=? WHERE id=?', (json.dumps(current), identity[0]))
                conn.execute('INSERT INTO preference_operations VALUES (?,?,?)', (identity[0], body.op_id, fingerprint))
            return profile(conn, identity[0])

    @app.post('/auth/verify')
    def verify(body: TokenRequest):
        with db() as conn:
            user_id = check_email_token(conn, body, 'verify')
            if user_id:
                conn.execute('UPDATE users SET verified=1 WHERE id=?', (user_id,))
        if not user_id:
            # Raise after the transaction commits so failed OTP attempts persist.
            raise HTTPException(400, 'Invalid, expired or reused token')
        return {'ok': True}

    @app.post('/auth/resend')
    def resend(identity=Depends(authenticate)):
        with db() as conn:
            validate_session(conn, identity)
            user = profile(conn, identity[0])
            if user['verified']:
                return {'email_delivery': 'already_verified'}
            email_cooldown(conn, 'verify:' + identity[0])
            code = email_token(conn, identity[0], 'verify')
        return {'email_delivery': code}

    @app.get('/auth/email-status')
    def email_status(identity=Depends(authenticate)):
        with db() as conn:
            validate_session(conn, identity)
            return app.state.email_queue.status(conn, identity[0])

    @app.post('/auth/forgot')
    def forgot(body: EmailRequest):
        email = body.email.strip().lower()
        if not valid_email(email):
            raise HTTPException(422, 'Invalid email')
        with db() as conn:
            # Same cooldown and response for known and unknown addresses.
            email_cooldown(conn, 'forgot:' + digest(email))
            user = conn.execute('SELECT id FROM users WHERE email=?', (email,)).fetchone()
            if user:
                try:
                    email_token(conn, user['id'], 'reset')
                except HTTPException as error:
                    if error.status_code != 503:
                        raise
                    # Public recovery must not disclose account existence when
                    # the private queue/key is temporarily unavailable.
        return {'message': 'If the account exists, recovery is requested.',
                'email_delivery': 'not_configured' if app.state.email_delivery.mode == 'not_configured' else 'requested'}

    @app.post('/auth/reset/check')
    def check_reset(body: TokenRequest):
        with db() as conn:
            user_id = check_email_token(conn, body, 'reset', consume=False)
        if not user_id:
            raise HTTPException(400, 'Invalid, expired or reused token')
        return {'valid': True}

    @app.post('/auth/reset')
    def reset(body: ResetRequest):
        if body.password != body.confirmation:
            raise HTTPException(422, 'Passwords do not match')
        with db() as conn:
            user_id = check_email_token(conn, body, 'reset')
            if user_id:
                conn.execute('UPDATE users SET password=? WHERE id=?', (hasher.hash(body.password), user_id))
                conn.execute('DELETE FROM sessions WHERE user_id=?', (user_id,))
        if not user_id:
            raise HTTPException(400, 'Invalid, expired or reused token')
        return {'ok': True, 'login_required': True}

    @app.post('/auth/password')
    def change_password(body: ChangePassword, identity=Depends(authenticate)):
        if body.password != body.confirmation:
            raise HTTPException(422, 'Passwords do not match')
        with db() as conn:
            validate_session(conn, identity)
            valid = verify_account_password(conn, identity[0], body.current_password, check_password)
            if valid:
                conn.execute('UPDATE users SET password=? WHERE id=?', (hasher.hash(body.password), identity[0]))
                conn.execute('DELETE FROM sessions WHERE user_id=?', (identity[0],))
        if not valid:
            raise HTTPException(403, 'Current password incorrect')
        return {'ok': True, 'login_required': True}

    @app.get('/notes')
    def list_notes(identity=Depends(authenticate)):
        with db() as conn:
            validate_session(conn, identity)
            return list_visible_notes(conn, identity[0])

    @app.get('/notes/{note_id}')
    def read_note(note_id: str, identity=Depends(authenticate)):
        with db() as conn:
            note, role = access(conn, note_id, identity)
            return serialize(conn, note, role, identity)

    @app.post('/sync')
    def sync(body: Operation, identity=Depends(authenticate)):
        # Preserve fingerprints for immutable operations created by the v1 client.
        fingerprint = digest(body.model_dump_json(exclude={'labels_format'} if 'labels_format' not in body.model_fields_set else set()))
        with db() as conn:
            validate_session(conn, identity)
            old = conn.execute('SELECT * FROM notes WHERE id=?', (body.note_id,)).fetchone()
            # Re-authorize before idempotency replay; revoke/lock must invalidate content replay too.
            role = 'owner'
            if old and not old['deleted']:
                old, role = access(conn, body.note_id, identity, 'owner' if body.kind == 'delete' else 'edit')
            elif old and old['owner_id'] != identity[0]:
                raise HTTPException(404, 'Note unavailable')
            prior = conn.execute('SELECT * FROM operations WHERE user_id=? AND op_id=?',
                                 (identity[0], body.op_id)).fetchone()
            if prior:
                if prior['fingerprint'] != fingerprint:
                    raise HTTPException(409, 'Operation ID reused with different data')
                # Replays contain metadata only; never return stale protected content.
                return json.loads(prior['result'])
            if old and old['deleted']:
                raise HTTPException(409, {'message': 'Remote note deleted', 'deleted': True})
            revision = old['revision'] if old else 0
            if revision != body.base_revision:
                raise HTTPException(409, {'message': 'Revision conflict', 'remote': serialize(conn, old, role, identity) if old else None})
            if body.kind == 'delete':
                if not old:
                    raise HTTPException(404, 'Note unavailable')
                conn.execute('UPDATE notes SET deleted=1,revision=revision+1,updated_at=? WHERE id=?', (now(), body.note_id))
                conn.execute('DELETE FROM shares WHERE note_id=?', (body.note_id,))
                conn.execute('DELETE FROM grants WHERE note_id=?', (body.note_id,))
                conn.execute('UPDATE attachments SET data=NULL,size=0,deleted=1 WHERE note_id=?', (body.note_id,))
            else:
                if not body.title.strip() or not plain_content(body.content).strip():
                    raise HTTPException(422, 'Title and content required')
                if old:
                    # Editor may change title/content only; owner manages pins/labels.
                    pinned = body.pinned_at if role == 'owner' else old['pinned_at']
                    labels = normalize_labels(conn, identity[0], body.labels, body.labels_format) if role == 'owner' else old['labels']
                    conn.execute('UPDATE notes SET title=?,content=?,revision=revision+1,updated_at=?,pinned_at=?,labels=? WHERE id=?',
                                 (body.title.strip(), body.content, now(), pinned, labels, body.note_id))
                else:
                    conn.execute('INSERT INTO notes (id,owner_id,title,content,revision,updated_at,pinned_at,labels) VALUES (?,?,?,?,1,?,?,?)',
                                 (body.note_id, identity[0], body.title.strip(), body.content, now(), body.pinned_at, normalize_labels(conn, identity[0], body.labels, body.labels_format)))
            result = {'id': body.note_id, 'revision': revision + 1, 'deleted': body.kind == 'delete'}
            conn.execute('INSERT INTO operations VALUES (?,?,?,?)',
                         (identity[0], body.op_id, fingerprint, json.dumps(result)))
            return result

    @app.post('/notes/{note_id}/protection')
    def protection(note_id: str, body: Protection, identity=Depends(authenticate)):
        if body.password is not None and body.password != body.confirmation:
            raise HTTPException(422, 'Passwords do not match')
        with db() as conn:
            note, _ = access(conn, note_id, identity, 'owner', unlocked=False)
            valid = not note['password'] or verify_note_password(conn, note, identity, body.current_password)
            if valid:
                conn.execute('UPDATE notes SET password=?,protection_version=protection_version+1,revision=revision+1,updated_at=? WHERE id=?',
                             (hasher.hash(body.password) if body.password is not None else None, now(), note_id))
                conn.execute('DELETE FROM grants WHERE note_id=?', (note_id,))
        if not valid:
            raise HTTPException(403, 'Current note password incorrect')
        return {'ok': True, 'revision': note['revision'] + 1, 'locked': body.password is not None}

    @app.post('/notes/{note_id}/unlock')
    def unlock(note_id: str, body: Unlock, identity=Depends(authenticate)):
        with db() as conn:
            note, role = access(conn, note_id, identity, unlocked=False)
            valid = verify_note_password(conn, note, identity, body.password)
            if valid:
                conn.execute('INSERT OR REPLACE INTO grants VALUES (?,?,?,?)',
                             (identity[1], note_id, note['protection_version'], time.time() + 300))
                result = {'ok': True, 'expires_in': 300}
                if body.foreground_session:
                    result['renew_after'] = 60
                if body.include_note:
                    result['note'] = serialize(conn, note, role, identity)
        if not valid:
            raise HTTPException(403, 'Note password incorrect')
        return result

    @app.post('/notes/{note_id}/keep-open')
    def keep_open(note_id: str, identity=Depends(authenticate)):
        with db() as conn:
            note, _ = access(conn, note_id, identity)
            if not note['password']:
                raise HTTPException(409, 'Protection changed')
            conn.execute('UPDATE grants SET expires=? WHERE session_digest=? AND note_id=?',
                         (time.time() + 300, identity[1], note_id))
        return {'expires_in': 300, 'renew_after': 60}

    @app.post('/notes/{note_id}/lock')
    def relock(note_id: str, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, unlocked=False)
            conn.execute('DELETE FROM grants WHERE session_digest=? AND note_id=?', (identity[1], note_id))
        return {'ok': True}

    @app.post('/notes/{note_id}/shares')
    def share(note_id: str, body: Share, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, 'owner')
            user = conn.execute('SELECT id FROM users WHERE email=?', (body.email.strip().lower(),)).fetchone()
            if not user:
                raise HTTPException(404, 'Recipient not registered')
            if user['id'] == identity[0]:
                raise HTTPException(422, 'Cannot share with yourself')
            # Upsert is also the deliberate role-change endpoint.
            conn.execute('INSERT INTO shares (note_id,user_id,role,shared_at) VALUES (?,?,?,?) '
                         'ON CONFLICT(note_id,user_id) DO UPDATE SET '
                         'seen_at=CASE WHEN shares.role!=excluded.role THEN NULL ELSE shares.seen_at END, role=excluded.role',
                         (note_id, user['id'], body.role, now()))
            touch_shares(conn, note_id)
            conn.execute('DELETE FROM grants WHERE note_id=? AND session_digest IN (SELECT digest FROM sessions WHERE user_id=?)',
                         (note_id, user['id']))
        return {'ok': True}

    # Revoking only reduces exposure, so a locked note need not be unlocked first.
    # Neither route returns recipient identities, which stay behind the unlock.
    @app.delete('/notes/{note_id}/shares/{user_id}')
    def revoke(note_id: str, user_id: str, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, 'owner', unlocked=False)
            conn.execute('DELETE FROM shares WHERE note_id=? AND user_id=?', (note_id, user_id))
            touch_shares(conn, note_id)
            conn.execute('DELETE FROM grants WHERE note_id=? AND session_digest IN (SELECT digest FROM sessions WHERE user_id=?)',
                         (note_id, user_id))
        return {'ok': True}

    @app.delete('/notes/{note_id}/shares')
    def revoke_all(note_id: str, identity=Depends(authenticate)):
        with db() as conn:
            access(conn, note_id, identity, 'owner', unlocked=False)
            conn.execute('DELETE FROM grants WHERE note_id=? AND session_digest IN '
                         '(SELECT digest FROM sessions WHERE user_id IN (SELECT user_id FROM shares WHERE note_id=?))',
                         (note_id, note_id))
            removed = conn.execute('DELETE FROM shares WHERE note_id=?', (note_id,)).rowcount
            touch_shares(conn, note_id)
        return {'ok': True, 'revoked': removed}

    return app
