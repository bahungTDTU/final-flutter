from io import BytesIO
from uuid import uuid4

from PIL import Image

from backend.tests.test_security import env, headers, make_note


def test_locked_editor_roster_and_photos_follow_active_sessions_and_current_permissions(env, monkeypatch):
    client, _, (owner, editor, stranger) = env
    note = '/notes/' + make_note(client, owner)
    password = {'password': 'note-password-123'}
    share = {'email': editor['user']['email'], 'role': 'editor'}
    client.post(note + '/shares', headers=headers(owner), json=share).raise_for_status()
    client.post(note + '/protection', headers=headers(owner), json={**password, 'confirmation': password['password']}).raise_for_status()
    owner_route, editor_route = (note + '/editors/' + str(uuid4()) for _ in range(2))
    assert client.post(editor_route, headers=headers(editor)).status_code == 423
    assert client.post(editor_route, headers=headers(stranger)).status_code == 404
    for actor in (owner, editor):
        client.post(note + '/unlock', headers=headers(actor), json=password).raise_for_status()
    png = BytesIO()
    Image.new('RGB', (8, 8), 'blue').save(png, format='PNG')
    client.post('/me/avatar?base_revision=0', headers={**headers(editor), 'Content-Type': 'image/png'}, content=png.getvalue()).raise_for_status()
    def roster():
        res = client.post(owner_route, headers=headers(owner))
        res.raise_for_status()
        return {row['id'] for row in res.json()}
    assert roster() == {owner['user']['id']}
    client.post(editor_route, headers=headers(editor)).raise_for_status()
    assert roster() == {u['user']['id'] for u in (owner, editor)}
    avatar = note + '/editor-avatars/' + editor['user']['id'] + '/1'
    assert client.get(avatar, headers=headers(owner)).headers['content-type'] == 'image/png'
    assert client.get(avatar, headers=headers(stranger)).status_code == 404
    client.delete(editor_route, headers=headers(editor)).raise_for_status()
    assert roster() == {owner['user']['id']}
    assert client.get(avatar, headers=headers(owner)).status_code == 404
    client.post(editor_route, headers=headers(editor)).raise_for_status()
    client.post(note + '/lock', headers=headers(editor)).raise_for_status()
    assert roster() == {owner['user']['id']}
    client.post(note + '/shares', headers=headers(owner), json={**share, 'role':'viewer'}).raise_for_status()
    client.post(note + '/unlock', headers=headers(editor), json=password).raise_for_status()
    assert client.post(editor_route, headers=headers(editor)).status_code == 403
    assert client.get(avatar, headers=headers(editor)).status_code == 403


def test_foreground_can_renew_past_five_minutes_but_cannot_restore_a_closed_grant(env, monkeypatch):
    import time
    client, _, (owner, _, _) = env
    route = '/notes/' + make_note(client, owner)
    password = {'password':'note-password-123'}
    client.post(route + '/protection', headers=headers(owner), json={**password, 'confirmation':password['password']}).raise_for_status()
    clock = time.time()
    monkeypatch.setattr(time, 'time', lambda: clock)
    info = client.post(route + '/unlock', headers=headers(owner), json={**password, 'foreground_session':True}).json()
    for _ in range(12):
        clock += info['renew_after']
        client.post(route + '/keep-open', headers=headers(owner)).raise_for_status()
    assert client.get(route, headers=headers(owner)).status_code == 200
    client.post(route + '/lock', headers=headers(owner)).raise_for_status()
    assert client.post(route + '/keep-open', headers=headers(owner)).status_code == 423
    client.post(route + '/unlock', headers=headers(owner), json=password).raise_for_status()
    clock += info['expires_in'] + 1
    assert client.post(route + '/keep-open', headers=headers(owner)).status_code == 423
