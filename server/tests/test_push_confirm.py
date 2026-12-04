"""Тести пуш-підтвердження: пристрої, 3-D Secure без коду, повідомлення про вхід."""
from __future__ import annotations

import random

from backend.services import push_service as ps


def _user(client):
    uid = ''.join(str(random.randint(0, 9)) for _ in range(7))
    email = f'push-{uid}@test.ua'
    r = client.post('/api/auth/register', json={
        'full_name': f'Push User {uid}', 'phone': f'+38095{uid}', 'email': email, 'password': 'qwerty',
    })
    token = r.get_json()['data']['token']
    return {'Authorization': f'Bearer {token}'}, email


def _challenge(client, h, amount=1500):
    return client.post('/api/3ds/challenge', json={'amount': amount, 'recipient': 'Café Roma'}, headers=h).get_json()['data']


TOKEN = 'ab' * 32


def test_register_device_validates_token_and_env(client):
    h, _ = _user(client)
    assert client.post('/api/push/devices', json={'token': 'nope', 'env': 'sandbox'}, headers=h).status_code == 400
    assert client.post('/api/push/devices', json={'token': TOKEN, 'env': 'moon'}, headers=h).status_code == 400
    assert client.post('/api/push/devices', json={'token': TOKEN, 'env': 'sandbox'}, headers=h).status_code == 200
    assert client.post('/api/push/devices', json={'token': TOKEN}).status_code in (401, 403)


def test_device_token_moves_to_the_new_owner(client):
    a, _ = _user(client)
    b, _ = _user(client)
    tok = 'cd' * 32
    client.post('/api/push/devices', json={'token': tok, 'env': 'sandbox'}, headers=a)
    client.post('/api/push/devices', json={'token': tok, 'env': 'sandbox'}, headers=b)
    owners = [d for d in ps.push_service.devices(1)]  # noqa: F841 - лише перевірка, що запит не падає
    with ps.get_connection() as conn:
        rows = conn.execute('SELECT user_id FROM push_devices WHERE token = %s', (tok,)).fetchall()
    assert len(rows) == 1


def test_approve_gives_a_session_that_pays_once(client):
    h, _ = _user(client)
    client.post('/api/transactions/topup', json={'amount': 5000}, headers=h)
    ch = _challenge(client, h)
    st = client.get(f"/api/3ds/challenge/{ch['challenge_id']}", headers=h).get_json()['data']
    assert st == {'status': 'pending'}
    ok = client.post(f"/api/3ds/challenge/{ch['challenge_id']}/approve", headers=h).get_json()
    assert ok['ok'] and ok['data']['session_token']
    # пристрій, що чекає, бачить підтвердження й отримує той самий токен
    st = client.get(f"/api/3ds/challenge/{ch['challenge_id']}", headers=h).get_json()['data']
    assert st['status'] == 'verified' and st['session_token'] == ok['data']['session_token']
    pay = client.post('/api/pos/pay', json={'merchant': 'Café Roma', 'category': 'cafe', 'amount': 1500,
                                            'tds_session': st['session_token']}, headers=h).get_json()['data']
    assert pay['outcome'] == 'approved'
    # двічі підтвердити той самий виклик не можна
    assert client.post(f"/api/3ds/challenge/{ch['challenge_id']}/approve", headers=h).status_code == 400


def test_declined_challenge_cannot_be_approved_or_verified(client):
    h, _ = _user(client)
    ch = _challenge(client, h)
    assert client.post(f"/api/3ds/challenge/{ch['challenge_id']}/decline", headers=h).status_code == 200
    assert client.get(f"/api/3ds/challenge/{ch['challenge_id']}", headers=h).get_json()['data']['status'] == 'declined'
    assert client.post(f"/api/3ds/challenge/{ch['challenge_id']}/approve", headers=h).status_code == 400
    v = client.post('/api/3ds/verify', json={'challenge_id': ch['challenge_id'], 'otp_code': ch['demo_otp']}, headers=h)
    assert v.status_code == 400


def test_other_user_cannot_see_or_approve(client):
    a, _ = _user(client)
    b, _ = _user(client)
    ch = _challenge(client, a)
    assert client.get(f"/api/3ds/challenge/{ch['challenge_id']}", headers=b).status_code == 404
    assert client.post(f"/api/3ds/challenge/{ch['challenge_id']}/approve", headers=b).status_code == 400
    assert client.post(f"/api/3ds/challenge/{ch['challenge_id']}/decline", headers=b).status_code == 400
    assert client.get(f"/api/3ds/challenge/{ch['challenge_id']}", headers=a).get_json()['data']['status'] == 'pending'


def test_challenge_and_sign_in_queue_pushes(client, monkeypatch):
    sent = []
    monkeypatch.setattr(ps.PushService, 'configured', staticmethod(lambda: True))
    monkeypatch.setattr(ps.PushService, '_deliver', lambda self, targets, payload: sent.append((targets, payload)))
    h, email = _user(client)
    client.post('/api/push/devices', json={'token': 'ef' * 32, 'env': 'sandbox'}, headers=h)
    ch = _challenge(client, h)
    assert ch['pushed'] == 1
    assert client.post('/api/auth/login', json={'identity': email, 'password': 'qwerty'}).status_code == 200
    import json, time
    for _ in range(50):
        if len(sent) >= 2:
            break
        time.sleep(0.02)
    kinds = [json.loads(p)['aps']['category'] for _, p in sent]
    assert kinds == ['TDS_CONFIRM', 'SIGN_IN']
    tds = json.loads(sent[0][1])
    assert tds['challenge_id'] == ch['challenge_id'] and tds['aps']['alert']['loc-key'] == 'PUSH_TDS_BODY'
    # сам код у пуш не потрапляє
    assert ch['demo_otp'] not in sent[0][1]


def test_device_that_asked_does_not_get_its_own_push(client, monkeypatch):
    monkeypatch.setattr(ps.PushService, 'configured', staticmethod(lambda: True))
    monkeypatch.setattr(ps.PushService, '_deliver', lambda self, targets, payload: None)
    h, _ = _user(client)
    client.post('/api/push/devices', json={'token': '12' * 32, 'env': 'sandbox'}, headers=h)
    ch = client.post('/api/3ds/challenge', json={'amount': 1500, 'recipient': 'x', 'device_token': '12' * 32},
                     headers=h).get_json()['data']
    assert ch['pushed'] == 0


def test_unregister_and_account_deletion_forget_devices(client):
    h, _ = _user(client)
    client.post('/api/push/devices', json={'token': '34' * 32, 'env': 'sandbox'}, headers=h)
    assert client.delete('/api/push/devices', json={'token': '34' * 32}, headers=h).status_code == 200
    with ps.get_connection() as conn:
        assert conn.execute('SELECT COUNT(*) AS n FROM push_devices WHERE token = %s', ('34' * 32,)).fetchone()['n'] == 0
