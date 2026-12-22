"""Регулярні платежі: розклад, списання рівно один раз, брак коштів, пауза, збій посеред платежу."""
from __future__ import annotations

import random
import threading
from datetime import date, datetime, timedelta

import pytest

from backend.database import get_connection
from backend.services.recurring_service import KYIV, RecurringService, next_after, recurring_service

TODAY = datetime.now(KYIV).date()


@pytest.fixture(autouse=True)
def _only_this_test(client):
    recurring_service.ensure_schema()
    with get_connection() as conn:
        conn.execute('DELETE FROM recurring_transactions')


def at(day: date, hour: int = 10, minute: int = 0) -> datetime:
    return datetime(day.year, day.month, day.day, hour, minute, tzinfo=KYIV)


def _user(client, balance=0):
    uid = ''.join(str(random.randint(0, 9)) for _ in range(7))
    r = client.post('/api/auth/register', json={
        'full_name': f'Rec User {uid}', 'phone': f'+38096{uid}', 'email': f'rec-{uid}@test.ua', 'password': 'qwerty'})
    h = {'Authorization': f"Bearer {r.get_json()['data']['token']}"}
    if balance:
        assert client.post('/api/transactions/topup', json={'amount': balance}, headers=h).status_code == 200
    return h, client.get('/api/dashboard', headers=h).get_json()['data']['account']['account_number']


def _balance(client, h):
    return float(client.get('/api/dashboard', headers=h).get_json()['data']['account']['balance'])


def _create(client, h, to, amount=100, first=TODAY, frequency='monthly', title='Rent'):
    return client.post('/api/recurring-transactions', headers=h, json={
        'title': title, 'amount': amount, 'recipient_account': to, 'frequency': frequency, 'next_run_date': first.isoformat()})


def _rows(client, h, lang='uk'):
    return client.get('/api/recurring-transactions', headers={**h, 'Accept-Language': lang}).get_json()['data']


def _notes(client, h, lang='uk'):
    return [n for n in client.get('/api/notifications', headers={**h, 'Accept-Language': lang}).get_json()['data']
            if n['type'].startswith('recurring')]


@pytest.mark.parametrize('day,freq,anchor,today,expected', [
    ('2026-01-31', 'monthly', 31, '2026-01-31', '2026-02-28'),
    ('2026-02-28', 'monthly', 31, '2026-02-28', '2026-03-31'),      # повертається на 31-ше
    ('2028-01-30', 'monthly', 30, '2028-01-30', '2028-02-29'),
    ('2026-11-30', 'quarterly', 30, '2026-11-30', '2027-02-28'),
    ('2026-12-20', 'weekly', 20, '2026-12-20', '2026-12-27'),
    ('2026-12-01', 'weekly', 1, '2026-12-20', '2026-12-22'),        # пропущене не наздоганяємо, день тижня той самий
    ('2026-12-20', 'biweekly', 20, '2026-12-20', '2027-01-03'),
    ('2026-12-31', 'daily', 31, '2026-12-31', '2027-01-01'),
    ('2026-01-15', 'monthly', 15, '2026-12-20', '2027-01-15'),
])
def test_schedule(day, freq, anchor, today, expected):
    d = date.fromisoformat
    assert next_after(d(day), freq, anchor, d(today)) == d(expected)


def test_due_payment_is_made_once_and_the_next_date_moves(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    assert _create(client, a, to, 120.5).status_code == 200
    assert recurring_service.run_due(at(TODAY, 8, 59))['done'] == 0      # до дев'ятої не списуємо
    assert recurring_service.run_due(at(TODAY))['done'] == 1
    for hour in (10, 11, 23):
        assert not any(recurring_service.run_due(at(TODAY, hour, 30)).values())
    assert _balance(client, a) == 879.5 and _balance(client, b) == 120.5
    row = _rows(client, a)[0]
    assert row['next_run_date'] == next_after(TODAY, 'monthly', TODAY.day, TODAY).isoformat()
    assert row['last'] == {'status': 'done', 'date': TODAY.isoformat(), 'hint': ''}
    note = _notes(client, a, 'en')
    assert [n['title'] for n in note] == ['Recurring payment made'] and note[0]['body'] == 'Rent · 120,50 TAX'
    tx = client.get('/api/transactions/history?limit=5', headers={**a, 'Accept-Language': 'en'}).get_json()['data'][0]
    assert tx['description'] == 'Recurring payment: Rent'


@pytest.mark.parametrize('frequency,step,amount,times', [('daily', 1, 10, 15), ('weekly', 7, 300, 12), ('monthly', 31, 8000, 12)])
def test_regularity_itself_is_not_fraud(client, frequency, step, amount, times):
    a, _ = _user(client, amount * times * 2)      # не до нуля: спустошення рахунку антифрод зупиняє справедливо
    b, to = _user(client)
    _create(client, a, to, amount, frequency=frequency)
    for i in range(times):
        day = date.fromisoformat(_rows(client, a)[0]['next_run_date'])
        done = recurring_service.run_due(at(day))['done']
        with get_connection() as conn:
            order = conn.execute('SELECT risk_score, risk_flags FROM payment_orders ORDER BY id DESC LIMIT 1').fetchone()
        assert done == 1, (i, order)
        with get_connection() as conn:      # минулий платіж справді в минулому, інакше антифрод бачить серію за хвилину
            for table in ('transactions', 'payment_orders', 'risk_events'):
                conn.execute(f"UPDATE {table} SET created_at = datetime(created_at, '-{step} day')")
    assert _balance(client, b) == amount * times


def test_fraud_checks_still_guard_scheduled_payments(client):
    from backend.services.fraud_engine import FraudEngine
    a, _ = _user(client, 5000)
    _, to = _user(client)
    for _ in range(3):
        client.post('/api/transactions/transfer', json={'recipient_account_number': to, 'amount': 700, 'description': 'x'}, headers=a)
    account_id = client.get('/api/dashboard', headers=a).get_json()['data']['account']['id']
    risk = FraudEngine().assess(account_id, to, 700, balance=2900, scheduled=True)
    assert 'duplicate_transfer' in risk.flags


def test_two_processes_at_once_pay_once(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    _create(client, a, to)
    gate, out = threading.Barrier(4), []

    def work():
        s = RecurringService()
        gate.wait()
        out.append(s.run_due(at(TODAY))['done'])
    threads = [threading.Thread(target=work) for _ in range(4)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    recurring_service.run_due(at(TODAY, 12))
    assert sum(out) <= 1 and len(out) == 4
    assert _balance(client, a) == 900 and _balance(client, b) == 100


def test_missing_money_is_retried_until_it_arrives(client):
    a, _ = _user(client)
    b, to = _user(client)
    _create(client, a, to)
    assert recurring_service.run_due(at(TODAY, 10))['retry'] == 1
    assert not any(recurring_service.run_due(at(TODAY, 10, 30)).values())     # рано
    assert recurring_service.run_due(at(TODAY, 11, 1))['retry'] == 1
    row = _rows(client, a, 'en')[0]['last']
    assert row['status'] == 'pending' and row['hint'] == 'Not enough funds on the account.'
    notes = _notes(client, a, 'en')
    assert [n['body'] for n in notes] == ['Rent · 100.00 TAX · We will try again today']      # одне, а не щогодини
    client.post('/api/transactions/topup', json={'amount': 500}, headers=a)
    assert recurring_service.run_due(at(TODAY, 12, 5))['done'] == 1
    assert _balance(client, a) == 400 and _balance(client, b) == 100


def test_missing_money_gives_up_at_the_end_of_the_day(client):
    a, _ = _user(client)
    _, to = _user(client)
    _create(client, a, to)
    recurring_service.run_due(at(TODAY, 22, 30))
    assert recurring_service.run_due(at(TODAY, 23, 35))['failed'] == 1
    client.post('/api/transactions/topup', json={'amount': 500}, headers=a)
    assert not any(recurring_service.run_due(at(TODAY + timedelta(days=1))).values())
    assert _balance(client, a) == 500
    assert _rows(client, a)[0]['last']['status'] == 'failed' and _rows(client, a)[0]['is_active']
    assert _notes(client, a, 'de')[0]['body'].startswith('Rent · 100,00 TAX · ')


def test_long_outage_charges_once(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    _create(client, a, to, frequency='daily')
    later = TODAY + timedelta(days=9)
    recurring_service.run_due(at(later))
    recurring_service.run_due(at(later, 12))
    assert _balance(client, b) == 100
    assert _rows(client, a)[0]['next_run_date'] == (later + timedelta(days=1)).isoformat()


def test_pause_stops_payments_and_resume_skips_missed_dates(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    rec = _create(client, a, to, frequency='weekly').get_json()['data']['id']
    # iPhone надсилає порожнє тіло: перемкнути
    assert client.patch(f'/api/recurring-transactions/{rec}/toggle', json={}, headers=a).get_json()['data'] == {'is_active': False}
    recurring_service.run_due(at(TODAY))
    assert _balance(client, b) == 0
    later = TODAY + timedelta(days=10)
    user_id = client.get('/api/dashboard', headers=a).get_json()['data']['account']['user_id']
    assert recurring_service.toggle(user_id, rec, None, today=later) is True
    assert _rows(client, a)[0]['next_run_date'] == (TODAY + timedelta(days=14)).isoformat()
    recurring_service.run_due(at(later))
    assert _balance(client, b) == 0


def test_pause_cancels_the_retry(client):
    a, _ = _user(client)
    b, to = _user(client)
    rec = _create(client, a, to).get_json()['data']['id']
    recurring_service.run_due(at(TODAY, 10))
    client.patch(f'/api/recurring-transactions/{rec}/toggle', json={'is_active': False}, headers=a)
    client.post('/api/transactions/topup', json={'amount': 500}, headers=a)
    recurring_service.run_due(at(TODAY, 12))
    assert _balance(client, b) == 0


def test_crash_after_the_money_moved_does_not_pay_twice(client, monkeypatch):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    _create(client, a, to)

    def boom(*args, **kwargs):
        raise RuntimeError('process killed')
    with monkeypatch.context() as m:
        m.setattr(recurring_service, '_finish', boom)
        assert recurring_service.run_due(at(TODAY, 10))['done'] == 0
    assert _balance(client, b) == 100
    assert not any(recurring_service.run_due(at(TODAY, 10, 5)).values())       # ще вважаємо спробу живою
    assert recurring_service.run_due(at(TODAY, 10, 15))['done'] == 1
    assert _balance(client, a) == 900 and _balance(client, b) == 100


def test_crash_before_the_money_moved_is_retried(client, monkeypatch):
    from backend.services.payment_core import PaymentCore
    a, _ = _user(client, 1000)
    b, to = _user(client)
    _create(client, a, to)

    def boom(*args, **kwargs):
        raise RuntimeError('process killed')
    with monkeypatch.context() as m:
        m.setattr(PaymentCore, '_execute_atomic_transfer', boom)
        recurring_service.run_due(at(TODAY, 10))
    assert _balance(client, a) == 1000
    assert recurring_service.run_due(at(TODAY, 10, 15))['done'] == 1
    assert _balance(client, b) == 100


def test_vanished_recipient_stops_the_payment(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    _create(client, a, to)
    assert client.delete('/api/auth/account', headers=b).status_code == 200
    assert recurring_service.run_due(at(TODAY))['failed'] == 1
    assert _balance(client, a) == 1000 and not _rows(client, a)[0]['is_active']


def test_bad_input_is_refused(client):
    a, own = _user(client, 1000)
    _, to = _user(client)
    bad = [{'recipient_account': ''}, {'recipient_account': 'KP-000'}, {'recipient_account': own}, {'amount': -5}, {'amount': 'nan'},
           {'frequency': 'hourly'}, {'next_run_date': '2020-01-01'}, {'next_run_date': 'soon'}, {'next_run_date': '9999-12-31'},
           {'title': 'x' * 81}, {'title': ' '}]
    good = {'title': 'Rent', 'amount': 5, 'recipient_account': to, 'frequency': 'monthly', 'next_run_date': TODAY.isoformat()}
    for patch in bad:
        assert client.post('/api/recurring-transactions', json={**good, **patch}, headers=a).status_code == 400, patch
    assert _rows(client, a) == []


def test_only_the_owner_manages_a_payment(client):
    a, _ = _user(client, 1000)
    b, to = _user(client)
    rec = _create(client, a, to).get_json()['data']['id']
    assert client.patch(f'/api/recurring-transactions/{rec}/toggle', json={'is_active': False}, headers=b).status_code == 400
    assert client.delete(f'/api/recurring-transactions/{rec}', headers=b).status_code == 404
    assert _rows(client, b) == [] and _rows(client, a)[0]['is_active']


def test_account_with_payment_history_can_be_deleted(client):
    a, _ = _user(client, 1000)
    _, to = _user(client)
    _create(client, a, to)
    recurring_service.run_due(at(TODAY))
    assert client.delete('/api/auth/account', headers=a).status_code == 200
    assert not any(recurring_service.run_due(at(TODAY + timedelta(days=40))).values())
