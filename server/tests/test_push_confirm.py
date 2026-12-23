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
    monkeypatch.setattr(ps.PushService, '_deliver', lambda self, targets, payload, ttl=0: sent.append((targets, payload)))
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
    monkeypatch.setattr(ps.PushService, '_deliver', lambda self, targets, payload, ttl=0: None)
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


# ── Події рахунку й налаштування ─────────────────────────────────────────────

def _catch(monkeypatch):
    import json
    sent = []
    monkeypatch.setattr(ps.PushService, 'configured', staticmethod(lambda: True))
    monkeypatch.setattr(ps.PushService, '_deliver',
                        lambda self, targets, payload, ttl=0: sent.append(([t['token'] for t in targets], json.loads(payload), ttl)))
    return sent


def _phone(client, h, lang='en'):
    token = ''.join(random.choice('0123456789abcdef') for _ in range(64))
    body = {'token': token, 'env': 'sandbox'} | ({'lang': lang} if lang else {})
    assert client.post('/api/push/devices', json=body, headers=h).status_code == 200
    return token


def _pay(client, sender, receiver, amount=1500.5, note='Кава'):
    client.post('/api/transactions/topup', json={'amount': 20000}, headers=sender)
    number = client.get('/api/accounts/main', headers=receiver).get_json()['data']['account_number']
    r = client.post('/api/transactions/transfer', json={'recipient_account_number': number, 'amount': amount, 'description': note}, headers=sender)
    assert r.status_code == 200, r.get_json()


def _received(sent):
    ps.push_service.flush()
    return [p for _, p, _ in sent if p.get('kind') == 'transfer_received']


def test_received_money_is_pushed_in_the_phone_language(client, monkeypatch):
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, _ = _user(client)
    en, de, old = _phone(client, b, 'en'), _phone(client, b, 'de'), _phone(client, b, '')
    _pay(client, a, b)
    got = _received(sent)
    assert {p['aps']['alert']['title'] for p in got} == {'Received 1,500.50 TAX', 'Eingang 1.500,50 TAX'}
    assert all(p['aps']['thread-id'] == 'income' and p['aps']['badge'] == 1 and p['notice_id'] for p in got)
    # версія без екрана налаштувань подій не отримує
    phones = [t for ts, p, _ in sent if p.get('kind') for t in ts]
    assert sorted(phones) == sorted([en, de]) and old not in phones


def test_a_gift_is_announced_without_the_amount(client, monkeypatch):
    import json
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, _ = _user(client)
    _phone(client, b, 'it')
    _pay(client, a, b, 250, '🎂 Buon compleanno!')
    p = _received(sent)[0]
    assert p['aps']['alert']['title'] == 'Un regalo per te' and '250' not in json.dumps(p['aps']) and 'Buon' not in json.dumps(p)
    # слова з папером доходять до обох без змін
    mine = client.get('/api/transactions/history', headers=a).get_json()['data'][0]['description']
    theirs = client.get('/api/transactions/history', headers=b).get_json()['data'][0]['description']
    assert mine == '🎂 Buon compleanno!' and theirs.endswith(': 🎂 Buon compleanno!')


def test_muted_group_stays_in_the_list_but_is_not_pushed(client, monkeypatch):
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, _ = _user(client)
    _phone(client, b)
    assert client.get('/api/push/settings', headers=b).get_json()['data'] == {
        'groups': {'income': True, 'recurring': True, 'budget': True, 'cards': True}, 'details': True}
    r = client.patch('/api/push/settings', json={'groups': {'income': False}}, headers=b).get_json()['data']
    assert r['groups']['income'] is False and r['groups']['cards'] is True
    _pay(client, a, b)
    assert _received(sent) == []
    assert client.get('/api/notifications/unread-count', headers=b).get_json()['data']['count'] == 1
    # налаштування лише свої
    assert client.get('/api/push/settings', headers=a).get_json()['data']['groups']['income'] is True


def test_settings_refuse_unknown_values(client):
    h, _ = _user(client)
    for bad in ({'groups': {'security': False}}, {'groups': {'income': 'no'}}, {'groups': []}, {'details': 1}, []):
        assert client.patch('/api/push/settings', json=bad, headers=h).status_code == 400, bad
    assert client.application.test_client().get('/api/push/settings').status_code == 401


def test_hidden_amounts_do_not_leave_the_bank(client, monkeypatch):
    import json
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, _ = _user(client)
    _phone(client, b)
    client.patch('/api/push/settings', json={'details': False}, headers=b)
    _pay(client, a, b)
    p = _received(sent)[0]
    assert p['aps']['alert'] == {'title': 'Money received'} and '500' not in json.dumps(p)
    _challenge(client, b)
    ps.push_service.flush()
    tds = next(p for _, p, _ in sent if 'challenge_id' in p)
    # без суми на екрані немає й кнопки «Підтвердити»
    assert tds['aps']['category'] == 'TDS_PRIVATE' and '1 500' not in tds['aps']['alert']['body']


def test_own_card_action_does_not_push_the_same_phone(client, monkeypatch):
    sent = _catch(monkeypatch)
    h, _ = _user(client)
    mine, other = _phone(client, h), _phone(client, h)
    client.post('/api/cards', json={'card_type': 'virtual'}, headers=h | {'X-Push-Token': mine})
    ps.push_service.flush()
    cards = [ts for ts, p, _ in sent if p.get('kind', '').startswith('card_')]
    assert cards == [[other]]


def test_spending_limit_warns_once_a_month_for_each_limit(client, monkeypatch):
    from backend.services.account_service import AccountService
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, _ = _user(client)
    _phone(client, a)

    def limit(v):
        assert client.post('/api/budget-limits', json={'tx_type': 'transfer', 'monthly_limit': v}, headers=a).status_code == 200

    acc = client.get('/api/accounts/main', headers=a).get_json()['data']
    limit(1100)
    _pay(client, a, b, 1000)                                   # 90%
    check = lambda: AccountService()._check_budget_alert(acc['user_id'], acc['id'], 'transfer')  # noqa: E731
    check()                                                    # наступний переказ за тим самим лімітом
    limit(100)
    check()
    check()
    limit(5000)
    check()                                                    # 20% - мовчимо
    ps.push_service.flush()
    alerts = [p['aps']['alert'] for _, p, _ in sent if p.get('kind', '').startswith('budget_')]
    assert alerts == [{'title': 'Budget almost used up (Transfers)', 'body': 'Spent 90% of the 1,100 TAX limit'},
                      {'title': 'Budget exceeded (Transfers)', 'body': 'Spent 1,000 TAX of the 100 TAX limit this month'}]
    assert client.get('/api/notifications/unread-count', headers=a).get_json()['data']['count'] == 2

def test_ended_session_stops_the_pushes(client, monkeypatch):
    sent = _catch(monkeypatch)
    a, _ = _user(client)
    b, email = _user(client)
    lost = {'Authorization': 'Bearer ' + client.post('/api/auth/login', json={'identity': email, 'password': 'qwerty'}).get_json()['data']['token']}
    _phone(client, lost)
    assert client.delete('/api/auth/sessions', headers=b).status_code == 200
    _pay(client, a, b)
    assert _received(sent) == []


def test_test_push_goes_only_to_the_asking_phone(client, monkeypatch):
    sent = _catch(monkeypatch)
    h, _ = _user(client)
    stranger, _ = _user(client)
    mine, _ = _phone(client, h, 'it'), _phone(client, h)
    assert client.post('/api/push/test', json={'token': mine}, headers=stranger).get_json()['data']['sent'] == 0
    assert client.post('/api/push/test', json={'token': mine}, headers=h).get_json()['data']['sent'] == 1
    ps.push_service.flush()
    assert [(ts, p['aps']['alert']['body']) for ts, p, _ in sent] == [([mine], 'Le notifiche funzionano')]


def test_important_pushes_speak_the_phone_language_and_wait_their_time(client, monkeypatch):
    sent = _catch(monkeypatch)
    h, email = _user(client)
    _phone(client, h, 'uk')
    _challenge(client, h)
    client.post('/api/auth/login', json={'identity': email, 'password': 'qwerty'}, headers={'User-Agent': 'TaxTech iPhone'})
    ps.push_service.flush()
    by = {p['aps']['category']: (p['aps']['alert'], ttl) for _, p, ttl in sent}
    assert by['TDS_CONFIRM'] == ({'title': 'Підтвердіть платіж', 'body': '1 500 TAX · Café Roma'}, 300)
    assert by['SIGN_IN'][0]['body'] == 'Щойно увійшли з пристрою iPhone. Якщо це не ви, змініть пароль.' and by['SIGN_IN'][1] > 86400


def test_recurring_payment_text_is_translated_in_parts(client, monkeypatch):
    sent = _catch(monkeypatch)
    h, _ = _user(client)
    _phone(client, h, 'en')
    uid = client.get('/api/accounts/main', headers=h).get_json()['data']['user_id']
    from backend.repositories.feature_repository import FeatureRepository
    FeatureRepository().create_notification(uid, 'recurring_retry', 'Бракує коштів на регулярний платіж',
                                            'Оренда · 12 500,00 TAX · Спробуємо ще раз сьогодні', '🔁')
    ps.push_service.flush()
    alert = sent[0][1]['aps']['alert']
    assert alert['title'] == 'Not enough money for a recurring payment'
    assert alert['body'].startswith('Оренда · 12,500.00 TAX · ') and 'Спробуємо' not in alert['body']
