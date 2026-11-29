import sqlite3

import pytest
from fastapi.testclient import TestClient

from backend.app import create_app
from backend.tests.test_security import env, headers, make_note
from backend.tests.test_sharing import mutation


@pytest.mark.parametrize('role', ['viewer', 'editor'])
def test_recipient_seen_acl_idempotency_and_role_change(env, role):
    client, app, (owner, recipient, stranger) = env
    note = make_note(client, owner)
    url = f'/notes/{note}'
    add = mutation(0, recipients=[{'email': recipient['user']['email'], 'role': role}])
    assert client.post(url + '/shares/sync', headers=headers(owner), json=add).status_code == 200
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is False
    assert 'share_seen' not in client.get(url, headers=headers(owner)).json()
    assert client.get('/notes', headers=headers(recipient)).json()[0]['share_seen'] is False
    for user in (owner, stranger):
        assert client.post(url + '/shares/seen', headers=headers(user)).status_code == 404
        assert client.get('/me/share-notifications', headers=headers(user)).json() == []
    assert client.post(url + '/shares/seen').status_code == 401
    assert client.post('/notes/absent/shares/seen', headers=headers(recipient)).status_code == 404
    for _ in range(2):
        assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 200
    with sqlite3.connect(app.state.database) as conn:
        stamp = conn.execute('SELECT seen_at FROM shares').fetchone()[0]
    assert stamp
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is True
    with sqlite3.connect(app.state.database) as conn:
        assert conn.execute('SELECT revision FROM notes WHERE id=?', (note,)).fetchone()[0] == 1
        assert conn.execute('SELECT revision FROM share_versions WHERE note_id=?', (note,)).fetchone()[0] == 1
        assert conn.execute('SELECT seen_at FROM shares').fetchone()[0] == stamp
    # Operation replay and same-role updates must not re-notify.
    assert client.post(url + '/shares/sync', headers=headers(owner), json=add).status_code == 200
    same = mutation(1, 'role', user_id=recipient['user']['id'], role=role)
    assert client.post(url + '/shares/sync', headers=headers(owner), json=same).status_code == 200
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is True
    change = mutation(2, 'role', user_id=recipient['user']['id'], role='editor' if role == 'viewer' else 'viewer')
    assert client.post(url + '/shares/sync', headers=headers(owner), json=change).status_code == 200
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is False
    assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 200
    with TestClient(create_app(app.state.database, start_email_worker=False)) as restarted:
        assert restarted.get(url, headers=headers(recipient)).json()['share_seen'] is True
    assert client.delete(url + '/shares/' + recipient['user']['id'], headers=headers(owner)).status_code == 200
    assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 404
    assert client.get('/me/share-notifications', headers=headers(recipient)).json() == []
    assert client.post(url + '/shares', headers=headers(owner), json={
        'email': recipient['user']['email'], 'role': role}).status_code == 200
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is False
    with sqlite3.connect(app.state.database) as conn:
        conn.execute('UPDATE notes SET deleted=1 WHERE id=?', (note,))
    assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 404
    assert client.get('/me/share-notifications', headers=headers(recipient)).json() == []


def test_locked_notification_is_neutral_and_legacy_upsert_respects_seen(env):
    client, _, (owner, recipient, _) = env
    note = make_note(client, owner)
    url = f'/notes/{note}'
    payload = {'email': recipient['user']['email'], 'role': 'viewer'}
    assert client.post(url + '/shares', headers=headers(owner), json=payload).status_code == 200
    assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 200
    assert client.post(url + '/shares', headers=headers(owner), json=payload).status_code == 200
    assert client.get(url, headers=headers(recipient)).json()['share_seen'] is True
    payload['role'] = 'editor'
    assert client.post(url + '/shares', headers=headers(owner), json=payload).status_code == 200
    assert client.post(url + '/protection', headers=headers(owner), json={
        'password': 'note-password-123', 'confirmation': 'note-password-123'}).status_code == 200
    listing = client.get('/notes', headers=headers(recipient)).json()[0]
    assert set(listing) == {'id', 'locked', 'revision', 'role', 'pinned_at', 'shared'}
    response = client.get('/me/share-notifications', headers=headers(recipient))
    assert response.json() == [{'note_id': note, 'share_seen': False}]
    assert response.headers['cache-control'] == 'private, no-store'
    assert client.post(url + '/shares/seen', headers=headers(recipient)).status_code == 200
    # Acknowledgement grants neither content access nor share management.
    assert client.get(url, headers=headers(recipient)).status_code == 423
    assert client.get(url + '/shares', headers=headers(recipient)).status_code == 403


def test_existing_database_migration_marks_old_shares_once(env):
    client, app, (owner, recipient, _) = env
    note = make_note(client, owner)
    url = f'/notes/{note}'
    client.post(url + '/shares', headers=headers(owner), json={
        'email': recipient['user']['email'], 'role': 'viewer'})
    # Recreate the historical schema in this test DB, retaining its data.
    with sqlite3.connect(app.state.database) as conn:
        conn.execute('ALTER TABLE shares DROP COLUMN seen_at')
    with TestClient(create_app(app.state.database, start_email_worker=False)) as restarted:
        assert restarted.get(url, headers=headers(recipient)).json()['share_seen'] is True
    with sqlite3.connect(app.state.database) as conn:
        assert conn.execute('SELECT seen_at=shared_at FROM shares').fetchone()[0] == 1
        conn.execute('UPDATE shares SET seen_at=NULL')
    with TestClient(create_app(app.state.database, start_email_worker=False)) as restarted:
        assert restarted.get(url, headers=headers(recipient)).json()['share_seen'] is False
