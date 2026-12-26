"""Google і Apple: вхід, реєстрація, прив'язка до старих акаунтів і обов'язкове підтвердження."""
from __future__ import annotations

import hashlib
import itertools
import json
import re
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from backend import config
from backend.database import get_connection, init_db
from backend.services import apple_auth, google_auth

WEB, IOS, APPLE_WEB = 'web.apps.googleusercontent.com', 'ios.apps.googleusercontent.com', 'com.eprisjournal.kopiyka.web'
_n = itertools.count(1)


@pytest.fixture(scope='module')
def key():
    return rsa.generate_private_key(public_exponent=65537, key_size=2048)


@pytest.fixture(autouse=True)
def setup(monkeypatch, key):
    monkeypatch.setattr(google_auth, '_google_key', lambda token: key.public_key())
    monkeypatch.setattr(apple_auth, '_apple_key', lambda token: key.public_key())
    monkeypatch.setattr(config, 'GOOGLE_WEB_CLIENT_ID', WEB)
    monkeypatch.setattr(config, 'GOOGLE_IOS_CLIENT_ID', IOS)
    monkeypatch.setattr(config, 'APPLE_WEB_CLIENT_ID', APPLE_WEB)


@pytest.fixture
def policy(monkeypatch):
    return lambda value: monkeypatch.setattr(config, 'IDENTITY_POLICY', value)


def proof(key, provider='google', *, sub=None, email='', nonce='raw', age=0, **claims):
    now = int(time.time()) - age
    body = {'iss': 'https://accounts.google.com' if provider == 'google' else apple_auth.APPLE_ISSUER,
            'aud': WEB if provider == 'google' else config.APPLE_CLIENT_ID,
            'sub': sub or f'{provider}-{next(_n)}', 'iat': now, 'exp': now + 3600,
            'nonce': hashlib.sha256(nonce.encode()).hexdigest(), 'email_verified': True, **claims}
    if email:
        body['email'] = email
    return {'identity_token': jwt.encode(body, key, algorithm='RS256', headers={'kid': 't'}), 'nonce': nonce}


def old_user(client, email, phone=None):
    n = next(_n)
    r = client.post('/api/auth/register', json={'full_name': 'Стара Людина', 'phone': phone or f'+38067{n:07d}',
                                                'email': email, 'password': 'secret123'})
    assert r.status_code == 200, r.get_json()
    client.delete_cookie('kp_session')
    return r.get_json()['data']


def bearer(d):
    return {'Authorization': f"Bearer {d['token']}"}


def google(client, body, **extra):
    r = client.post('/api/auth/google', json={**body, **extra})
    client.delete_cookie('kp_session')
    return r


# ── вхід і реєстрація ────────────────────────────────────────────────────────

def test_deleted_account_leaves_no_link_and_can_start_again(client, key):
    me = google(client, proof(key, sub='gone', email='gone@gmail.com')).get_json()['data']
    assert client.delete('/api/auth/account', headers=bearer(me)).status_code == 200
    with get_connection() as conn:
        assert conn.execute("SELECT id FROM user_identities WHERE subject = 'gone'").fetchone() is None
    again = google(client, proof(key, sub='gone', email='gone@gmail.com')).get_json()['data']
    assert again['created'] is True and again['token'] != me['token']


def test_google_registers_then_signs_in(client, key):
    first = google(client, proof(key, sub='g1', email='New.One@gmail.com'), full_name='Нова Людина').get_json()['data']
    assert first['created'] is True and first['link_required'] is False
    assert first['user']['full_name'] == 'Нова Людина' and first['user']['email'] == 'new.one@gmail.com'
    assert first['user']['phone'] == ''                       # службовий рядок назовні не йде
    assert first['user']['bank_account_number'].startswith('KP-')
    again = google(client, proof(key, sub='g1', email='changed@gmail.com')).get_json()['data']
    assert again['created'] is False and again['user']['id'] == first['user']['id']
    assert client.get('/api/auth/me', headers=bearer(again)).get_json()['data']['phone'] == ''


def test_google_token_from_iphone_client_is_accepted(client, key):
    assert google(client, proof(key, aud=IOS)).status_code == 200


def test_apple_token_from_website_is_accepted(client, key):
    a = client.post('/api/auth/apple', json=proof(key, 'apple', sub='a-both')).get_json()['data']
    b = client.post('/api/auth/apple', json=proof(key, 'apple', sub='a-both', aud=APPLE_WEB)).get_json()['data']
    assert a['user']['id'] == b['user']['id'] and b['created'] is False


@pytest.mark.parametrize('bad', [
    {'aud': 'someone.else'}, {'iss': 'https://evil.example'}, {'age': 7200}, {'iss': apple_auth.APPLE_ISSUER},
])
def test_wrong_google_tokens_rejected(client, key, bad):
    assert google(client, proof(key, **bad)).status_code == 401


def test_wrong_nonce_signature_and_provider_rejected(client, key):
    assert google(client, {**proof(key), 'nonce': 'other'}).status_code == 401
    assert google(client, proof(rsa.generate_private_key(public_exponent=65537, key_size=2048))).status_code == 401
    assert google(client, {}).status_code == 401
    assert google(client, proof(key, 'apple')).status_code == 401
    unsigned = jwt.encode({'sub': 'x', 'aud': WEB}, None, algorithm='none')
    assert google(client, {'identity_token': unsigned, 'nonce': 'raw'}).status_code == 401


def test_google_off_until_configured(client, key, monkeypatch):
    monkeypatch.setattr(config, 'GOOGLE_WEB_CLIENT_ID', '')
    monkeypatch.setattr(config, 'GOOGLE_IOS_CLIENT_ID', '')
    assert google(client, proof(key)).status_code == 401
    assert client.get('/api/auth/providers').get_json()['data']['google'] == {'web': '', 'ios': ''}


def test_password_never_opens_a_google_account(client, key):
    google(client, proof(key, email='nopass@gmail.com'))
    for password in ('!', '', 'secret123'):
        assert client.post('/api/auth/login', json={'identity': 'nopass@gmail.com', 'password': password}).status_code == 401


# ── пошта вже має рахунок ────────────────────────────────────────────────────

def test_existing_email_is_not_linked_silently(client, key):
    old = old_user(client, 'twin@gmail.com')
    body = proof(key, sub='twin', email='Twin@gmail.com')
    r = google(client, body)
    assert r.status_code == 409
    assert r.get_json()['code'] == 'link_existing' and r.get_json()['data'] == {'email': 'twin@gmail.com', 'can_claim': True}
    # той самий токен прив'язуємо після входу паролем
    linked = client.post('/api/auth/identities/google', json=body, headers=bearer(old))
    assert linked.get_json()['data']['linked'] == [{'provider': 'google', 'email': 'twin@gmail.com'}]
    assert google(client, body).get_json()['data']['user']['id'] == old['user']['id']
    assert client.post('/api/auth/login', json={'identity': 'twin@gmail.com', 'password': 'secret123'}).status_code == 200


def test_claim_without_password_cancels_old_access(client, key):
    old = old_user(client, 'forgot@gmail.com')
    r = google(client, proof(key, sub='forgot', email='forgot@gmail.com'), claim=True)
    assert r.status_code == 200 and r.get_json()['data']['user']['id'] == old['user']['id']
    assert client.get('/api/auth/me', headers=bearer(old)).status_code == 401
    assert client.post('/api/auth/login', json={'identity': 'forgot@gmail.com', 'password': 'secret123'}).status_code == 401


@pytest.mark.parametrize('claims', [{'email_verified': False}, {}])
def test_claim_needs_an_address_google_answers_for(client, key, claims):
    email = f'someone{next(_n)}@' + ('gmail.com' if claims else 'ukr.net')
    old = old_user(client, email)
    r = google(client, proof(key, email=email, **claims), claim=True)
    assert r.status_code == 409 and r.get_json()['data']['can_claim'] is False
    assert client.get('/api/auth/me', headers=bearer(old)).status_code == 200


def test_claim_cannot_replace_another_google(client, key):
    old = old_user(client, 'taken@gmail.com')
    client.post('/api/auth/identities/google', json=proof(key, sub='owner'), headers=bearer(old))
    assert google(client, proof(key, sub='stranger', email='taken@gmail.com'), claim=True).status_code == 409


def test_apple_in_old_app_versions_keeps_working(client, key):
    old = old_user(client, 'apple.twin@icloud.com')
    body = proof(key, 'apple', sub='old-app', email='apple.twin@icloud.com')
    r = client.post('/api/auth/apple', json={**body, 'can_link': True})
    assert r.status_code == 409 and r.get_json()['data']['can_claim'] is False
    r = client.post('/api/auth/apple', json=body).get_json()['data']
    assert r['created'] is True and r['user']['id'] != old['user']['id']


# ── прив'язка ────────────────────────────────────────────────────────────────

def test_link_conflicts_and_unlink(client, key):
    a, b = old_user(client, 'a@link.ua'), old_user(client, 'b@link.ua')
    url = '/api/auth/identities/google'
    assert client.post(url, json=proof(key, sub='one'), headers=bearer(a)).status_code == 200
    assert client.post(url, json=proof(key, sub='one'), headers=bearer(a)).status_code == 200      # повтор нічого не ламає
    assert client.post(url, json=proof(key, sub='one'), headers=bearer(b)).status_code == 409      # уже чужий
    assert client.post(url, json=proof(key, sub='two'), headers=bearer(a)).status_code == 409      # другий Google не стає
    assert client.post('/api/auth/identities/github', json=proof(key), headers=bearer(a)).status_code == 400
    assert client.post(url, json=proof(key)).status_code == 401
    assert client.delete(url, headers=bearer(a)).get_json()['data']['linked'] == []                # є пароль - можна


def test_last_way_in_cannot_be_removed(client, key, policy):
    me = google(client, proof(key)).get_json()['data']
    assert client.delete('/api/auth/identities/google', headers=bearer(me)).status_code == 400
    client.post('/api/auth/identities/apple', json=proof(key, 'apple'), headers=bearer(me))
    assert client.delete('/api/auth/identities/google', headers=bearer(me)).status_code == 200
    old = old_user(client, 'keep@link.ua')
    client.post('/api/auth/identities/google', json=proof(key), headers=bearer(old))
    policy('all')
    assert client.delete('/api/auth/identities/google', headers=bearer(old)).status_code == 400


def test_first_apple_accounts_are_carried_over_once(client, key):
    with get_connection() as conn:
        conn.execute("INSERT INTO users(full_name, phone, email, password_hash) VALUES('Перша', 'apple:legacy.1', 'legacy@icloud.com', 'x')")
    init_db()
    init_db()
    r = client.post('/api/auth/apple', json=proof(key, 'apple', sub='legacy.1')).get_json()['data']
    assert r['created'] is False and r['user']['email'] == 'legacy@icloud.com' and r['user']['phone'] == ''
    client.delete_cookie('kp_session')
    client.post('/api/auth/identities/google', json=proof(key, sub='legacy-g'), headers=bearer(r))
    assert client.delete('/api/auth/identities/apple', headers=bearer(r)).status_code == 200
    init_db()                                                 # відв'язане після перезапуску не повертається
    st = client.get('/api/auth/identities', headers=bearer(r)).get_json()['data']
    assert [x['provider'] for x in st['linked']] == ['google'] and st['has_password'] is False


# ── обов'язкове підтвердження ────────────────────────────────────────────────

@pytest.mark.parametrize('value', ['register', 'all'])
def test_password_registration_closed(client, key, policy, value):
    policy(value)
    r = client.post('/api/auth/register', json={'full_name': 'Х Х', 'phone': '+380501112233', 'email': 'x@y.ua', 'password': 'secret123'})
    assert r.status_code == 403 and r.get_json()['code'] == 'identity_required'
    assert google(client, proof(key)).status_code == 200


def test_old_account_is_closed_until_linked(client, key, policy):
    old = old_user(client, 'closed@old.ua')
    h = bearer(old)
    assert client.get('/api/accounts/main', headers=h).status_code == 200
    policy('register')
    assert client.get('/api/accounts/main', headers=h).status_code == 200
    policy('all')
    r = client.get('/api/accounts/main', headers=h)                 # уже відкрита сесія теж закривається
    assert r.status_code == 403 and r.get_json()['code'] == 'link_required'
    fresh = client.post('/api/auth/login', json={'identity': 'closed@old.ua', 'password': 'secret123'}).get_json()['data']
    client.delete_cookie('kp_session')
    assert fresh['link_required'] is True
    assert client.get('/api/auth/me', headers=h).get_json()['data']['link_required'] is True
    assert client.get('/api/auth/pin/status', headers=h).get_json()['data']['has_pin'] is False
    assert client.put('/api/auth/password', json={'old_password': 'secret123', 'new_password': 'secret456'}, headers=h).status_code == 403
    assert client.post('/api/auth/identities/apple', json=proof(key, 'apple'), headers=h).get_json()['data']['link_required'] is False
    assert client.get('/api/accounts/main', headers=h).status_code == 200


def test_every_protected_route_is_closed(app, client, policy):
    """Нові маршрути закриті самі: відкрито лише те, що перелічено в LINK_FREE_ENDPOINTS."""
    from backend.routes.helpers import LINK_FREE_ENDPOINTS
    h = bearer(old_user(client, 'routes@old.ua'))
    policy('all')
    leaked, checked = [], 0
    for rule in app.url_map.iter_rules():
        if not rule.rule.startswith('/api/') or rule.endpoint in LINK_FREE_ENDPOINTS:
            continue
        url = re.sub(r'<[^>]+>', '1', rule.rule)
        for method in rule.methods - {'HEAD', 'OPTIONS'}:
            anon = client.open(url, method=method, json={})
            if anon.status_code != 401 or anon.get_json().get('error') != 'Потрібна авторизація.':
                continue                                      # відкритий маршрут або вхід за підписом магазину
            checked += 1
            r = client.open(url, method=method, json={}, headers=h)
            if r.status_code != 403 or r.get_json().get('code') != 'link_required':
                leaked.append((method, rule.rule, r.status_code))
    assert not leaked and checked > 60, (checked, leaked)


def test_exempt_accounts_and_linked_stay_open(client, key, policy):
    demo = old_user(client, 'someone@kopiyka.test')
    policy('all')
    assert client.get('/api/accounts/main', headers=bearer(demo)).status_code == 200
    assert client.get('/api/accounts/main', headers=bearer(google(client, proof(key)).get_json()['data'])).status_code == 200


def test_screen_code_does_not_bypass_google(app, client, key):
    app.config['AUTH_RESET_SHOW_CODE'] = True
    google(client, proof(key, email='reset@gmail.com'))
    r = client.post('/api/auth/password/forgot', json={'identity': 'reset@gmail.com'})
    assert r.status_code == 400 and 'demo_code' not in json.dumps(r.get_json())


# ── підтвердження платежу ────────────────────────────────────────────────────

def test_confirm_only_by_own_and_fresh_token(client, key):
    from backend.services.auth_service import AuthService
    svc = AuthService()
    me = google(client, proof(key, sub='payer')).get_json()['data']['user']['id']
    google(client, proof(key, sub='other-payer'))
    svc.confirm_identity(me, {'provider': 'google', **proof(key, sub='payer')})
    for bad in (proof(key, sub='other-payer'), proof(key, sub='unknown'), proof(key, sub='payer', age=400), {}):
        with pytest.raises(ValueError):
            svc.confirm_identity(me, {'provider': 'google', **bad})


# ── сторінка переходу ────────────────────────────────────────────────────────

def test_round_trip_page(client):
    go = client.get('/auth/go?provider=google')
    assert go.status_code == 200 and WEB in go.get_data(as_text=True) and go.headers['Cache-Control'] == 'no-store'
    back = client.post('/auth/return', data={'id_token': 'a.b.c', 'state': '</script><script>alert(1)</script>'})
    html = back.get_data(as_text=True)
    assert '</script><script>alert' not in html and '\\u003c/script>' in html
    assert '"posted": null' in client.get('/auth/return').get_data(as_text=True)
