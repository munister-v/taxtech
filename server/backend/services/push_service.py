"""Пуш-сповіщення через APNs: пристрої користувача й надсилання.

Пристрій реєструє свій APNs-токен після входу (POST /api/push/devices). Сервер шле на нього:
  - запит підтвердити платіж 3-D Secure (категорія TDS_CONFIRM, кнопки «Підтвердити» / «Відхилити»);
  - повідомлення про новий вхід в акаунт (категорія SIGN_IN);
  - події рахунку, які й так лягають у список сповіщень: надходження, регулярні платежі, ліміти, картки.
Перші два приходять завжди, події рахунку власник вмикає й вимикає за групами (push_prefs).

Події йдуть лише на пристрої, що назвали мову (`lang`): стара версія застосунку не має екрана, де їх вимкнути.

Ключ APNs (.p8) лежить лише на сервері: APNS_KEY_PATH, APNS_KEY_ID, APNS_TEAM_ID, APNS_TOPIC.
Без них надсилання тихо пропускається - підтвердження в застосунку й код працюють і так.
Сам ключ, JWT і токени пристроїв ніколи не пишемо в журнал.
"""
from __future__ import annotations

import hashlib
import json
import logging
import os
import subprocess
import threading
import time
from typing import Callable, Optional

import jwt

from ..config import USE_PG
from ..database import get_connection
from ..i18n import LANGS, tr_any

log = logging.getLogger(__name__)

_ENVS = ('production', 'sandbox')
_HOSTS = {'production': 'https://api.push.apple.com', 'sandbox': 'https://api.sandbox.push.apple.com'}
_MAX_DEVICES = 10
_DAY = 86400

# групи, якими керує власник, і види сповіщень у них
GROUPS = {
    'income': ('transfer_received',),
    'recurring': ('recurring_paid', 'recurring_retry', 'recurring_failed'),
    'budget': ('budget_warning', 'budget_exceeded'),
    'cards': ('card_issued', 'card_blocked', 'card_unblocked', 'card_closed', 'card_topup'),
}
_GROUP_OF = {kind: group for group, kinds in GROUPS.items() for kind in kinds}


def _session_key(token: str) -> str:
    return 'sha256:' + hashlib.sha256(token.encode('utf-8')).hexdigest()


def _caller_token() -> str:
    """Токен телефона, з якого прийшов поточний запит: про власну дію він і так знає."""
    from flask import has_request_context, request
    return (request.headers.get('X-Push-Token') or '').strip() if has_request_context() else ''


class PushService:
    def __init__(self) -> None:
        self._ready = False
        self._jwt: Optional[str] = None
        self._jwt_at = 0.0
        self._lock = threading.Lock()
        self._sending: list[threading.Thread] = []

    # ── Пристрої ──────────────────────────────────────────────────────────────

    def _ensure_schema(self) -> None:
        if self._ready:
            return
        with get_connection() as conn:
            conn.execute("""
                CREATE TABLE IF NOT EXISTS push_devices (
                    token VARCHAR(200) PRIMARY KEY,
                    user_id INTEGER NOT NULL,
                    env VARCHAR(16) NOT NULL,
                    created DOUBLE PRECISION NOT NULL,
                    seen DOUBLE PRECISION NOT NULL
                )""")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_push_devices_user ON push_devices (user_id)")
            conn.execute("""
                CREATE TABLE IF NOT EXISTS push_prefs (
                    user_id INTEGER PRIMARY KEY,
                    muted VARCHAR(200) NOT NULL DEFAULT '',
                    details INTEGER NOT NULL DEFAULT 1
                )""")
        # таблиця пристроїв могла бути створена без нових колонок
        for ddl in ("lang VARCHAR(2) NOT NULL DEFAULT ''", 'session_id INTEGER'):
            try:
                with get_connection() as conn:
                    conn.execute(f'ALTER TABLE push_devices ADD COLUMN {"IF NOT EXISTS " if USE_PG else ""}{ddl}')
            except Exception:
                pass      # SQLite: колонка вже є
        self._ready = True

    @staticmethod
    def _valid_token(token: str) -> bool:
        return 32 <= len(token) <= 200 and all(c in '0123456789abcdefABCDEF' for c in token)

    def register(self, user_id: int, token: str, env: str, lang: str = '', session: str = '') -> None:
        token = (token or '').strip()
        if not self._valid_token(token):
            raise ValueError('Некоректний токен пристрою.')
        if env not in _ENVS:
            raise ValueError('Середовище: production або sandbox.')
        self._ensure_schema()
        now = time.time()
        lang = lang if lang in LANGS else ''
        with get_connection() as conn:
            # пристрій живе разом із сесією: завершили її - пуші цього акаунта на телефон більше не йдуть
            row = conn.execute("SELECT id FROM sessions WHERE token = %s OR token = %s",
                               (session, _session_key(session))).fetchone() if session else None
            # токен належить одному пристрою: після зміни акаунта на телефоні він переходить до нового власника
            conn.execute("DELETE FROM push_devices WHERE token = %s", (token,))
            conn.execute("INSERT INTO push_devices (token, user_id, env, created, seen, lang, session_id) "
                         "VALUES (%s, %s, %s, %s, %s, %s, %s)",
                         (token, user_id, env, now, now, lang, row['id'] if row else None))
            # не більше десяти пристроїв: найстаріші відпадають
            rows = conn.execute("SELECT token FROM push_devices WHERE user_id = %s ORDER BY seen DESC", (user_id,)).fetchall()
            for r in rows[_MAX_DEVICES:]:
                conn.execute("DELETE FROM push_devices WHERE token = %s", (r['token'],))

    def unregister(self, user_id: int, token: str) -> None:
        self._ensure_schema()
        with get_connection() as conn:
            conn.execute("DELETE FROM push_devices WHERE token = %s AND user_id = %s", ((token or '').strip(), user_id))

    def devices(self, user_id: int) -> list[dict]:
        self._ensure_schema()
        with get_connection() as conn:
            rows = conn.execute("SELECT d.token, d.env, d.lang FROM push_devices d LEFT JOIN sessions s ON s.id = d.session_id "
                                "WHERE d.user_id = %s AND (d.session_id IS NULL OR s.id IS NOT NULL)", (user_id,)).fetchall()
        return [dict(r) for r in rows]

    def forget_user(self, user_id: int) -> None:
        self._ensure_schema()
        with get_connection() as conn:
            for table in ('push_devices', 'push_prefs'):
                conn.execute(f'DELETE FROM {table} WHERE user_id = %s', (user_id,))

    # ── Налаштування власника ─────────────────────────────────────────────────

    def prefs(self, user_id: int) -> dict:
        """{'groups': {група: чи надсилати}, 'details': чи показувати суми й імена в тексті пуша}."""
        self._ensure_schema()
        with get_connection() as conn:
            row = conn.execute("SELECT muted, details FROM push_prefs WHERE user_id = %s", (user_id,)).fetchone()
        muted = set((row['muted'] if row else '').split(','))
        return {'groups': {g: g not in muted for g in GROUPS}, 'details': bool(row['details']) if row else True}

    def set_prefs(self, user_id: int, change: dict) -> dict:
        """Змінює лише те, що назвали; невідомі групи й не-булеві значення відхиляє."""
        now = self.prefs(user_id)
        groups = change.get('groups', {})
        if not isinstance(groups, dict) or any(g not in GROUPS or not isinstance(v, bool) for g, v in groups.items()):
            raise ValueError('Некоректні налаштування сповіщень.')
        details = change.get('details', now['details'])
        if not isinstance(details, bool):
            raise ValueError('Некоректні налаштування сповіщень.')
        now['groups'].update(groups)
        muted = ','.join(g for g, on in now['groups'].items() if not on)
        with get_connection() as conn:
            conn.execute("INSERT INTO push_prefs (user_id, muted, details) VALUES (%s, %s, %s) "
                         "ON CONFLICT (user_id) DO UPDATE SET muted = excluded.muted, details = excluded.details",
                         (user_id, muted, int(details)))
        return {'groups': now['groups'], 'details': details}

    # ── Надсилання ────────────────────────────────────────────────────────────

    @staticmethod
    def configured() -> bool:
        return all(os.getenv(k) for k in ('APNS_KEY_PATH', 'APNS_KEY_ID', 'APNS_TEAM_ID')) and os.path.isfile(os.getenv('APNS_KEY_PATH', ''))

    def _token(self) -> str:
        # JWT для APNs живе до години; оновлюємо раз на 50 хвилин
        with self._lock:
            if self._jwt and time.time() - self._jwt_at < 3000:
                return self._jwt
            with open(os.environ['APNS_KEY_PATH'], 'r', encoding='utf-8') as f:
                key = f.read()
            self._jwt = jwt.encode({'iss': os.environ['APNS_TEAM_ID'], 'iat': int(time.time())}, key,
                                   algorithm='ES256', headers={'kid': os.environ['APNS_KEY_ID']})
            self._jwt_at = time.time()
            return self._jwt

    def send(self, user_id: int, key: str, args: list[str], category: str, data: Optional[dict] = None,
             exclude: Optional[str] = None) -> int:
        """Важливе: підтвердження платежу й новий вхід. Приходить завжди. Повертає, скільки пристроїв отримають.

        Телефон, що назвав мову, отримує готовий текст; старій версії йде ключ із Localizable.strings
        застосунку (`<key>_TITLE` і `<key>_BODY`) з підстановками args.
        """
        args = [str(a) for a in args]
        details = self.prefs(user_id)['details']
        title, body = {
            'PUSH_TDS': ('Підтвердіть платіж', ' · '.join(args)),
            'PUSH_SIGNIN': ('Новий вхід', f'Щойно увійшли з пристрою {args[0]}. Якщо це не ви, змініть пароль.'),
        }[key]
        if key == 'PUSH_TDS' and not details:
            # суми не видно - то й підтвердити з пуша не можна: лише відкрити застосунок
            body, category = 'Відкрийте TaxTech, щоб побачити суму', 'TDS_PRIVATE'

        def alert(lang: str) -> dict:
            if lang:
                return {'title': tr_any(title, lang), 'body': tr_any(body, lang)}
            return {'title-loc-key': f'{key}_TITLE', 'loc-key': f'{key}_BODY', 'loc-args': args}

        # запит на платіж живе п'ять хвилин, тож і пуш пізніше не потрібен; про вхід скажемо й за тиждень
        ttl = 300 if key == 'PUSH_TDS' else 7 * _DAY
        targets = [d for d in self.devices(user_id) if d['token'] != exclude]
        return self._queue(targets, alert, {'sound': 'default', 'category': category, 'interruption-level': 'time-sensitive',
                                            'thread-id': 'security'}, data, ttl)

    def notice(self, user_id: int, notice_id: int, kind: str, title: str, body: str, unread: int) -> int:
        """Подія рахунку, щойно записана у список сповіщень. Тексти - українські, як у списку."""
        group = _GROUP_OF.get(kind)
        if not group or not self.configured():
            return 0
        # заблокував картку з цього телефона - сам собі пуш не потрібен
        skip = _caller_token() if group == 'cards' else ''
        targets = [d for d in self.devices(user_id) if d['lang'] and d['token'] != skip]
        prefs = self.prefs(user_id)
        if not targets or not prefs['groups'][group]:
            return 0
        if not prefs['details']:
            title, body = ('Надходження на рахунок' if group == 'income' else title), ''

        def alert(lang: str) -> dict:
            out = {'title': tr_any(title, lang)}
            if body:
                out['body'] = tr_any(body, lang)
            return out

        return self._queue(targets, alert, {'sound': 'default', 'category': 'NOTICE', 'thread-id': group, 'badge': unread},
                           {'kind': kind, 'notice_id': notice_id}, _DAY)

    def test(self, user_id: int, token: str) -> int:
        """Пробний пуш на телефон, з якого просять."""
        targets = [d for d in self.devices(user_id) if d['token'] == token]
        return self._queue(targets, lambda lang: {'title': 'TaxTech', 'body': tr_any('Сповіщення працюють', lang)},
                           {'sound': 'default', 'category': 'NOTICE'}, {'kind': 'test'}, 60)

    def _queue(self, targets: list[dict], alert: Callable[[str], dict], aps: dict, data: Optional[dict], ttl: int) -> int:
        if not targets or not self.configured():
            return 0
        for lang in sorted({d['lang'] for d in targets}):
            payload = json.dumps({'aps': {'alert': alert(lang), **aps}, **(data or {})}, ensure_ascii=False)
            t = threading.Thread(target=self._deliver, args=([d for d in targets if d['lang'] == lang], payload, ttl), daemon=True)
            with self._lock:
                self._sending = [x for x in self._sending if x.is_alive()] + [t]
            t.start()
        return len(targets)

    def flush(self, timeout: float = 20) -> None:
        """Дочекатися надсилання: скрипт із таймера завершується одразу й обірвав би його."""
        until = time.time() + timeout
        for t in list(self._sending):
            t.join(max(0, until - time.time()))

    def _deliver(self, targets: list[dict], payload: str, ttl: int = 0) -> None:
        topic = os.getenv('APNS_TOPIC', 'com.eprisjournal.kopiyka')
        try:
            auth = self._token()
        except Exception as exc:  # ключ не читається - причину без вмісту ключа
            log.warning('APNs: cannot build token (%s)', type(exc).__name__)
            return
        for d in targets:
            url = f"{_HOSTS[d['env']]}/3/device/{d['token']}"
            # HTTP/2 є в curl, а не в стандартній бібліотеці Python; заголовки йдуть через stdin, щоб JWT не потрапив у список процесів
            headers = (f'authorization: bearer {auth}\napns-topic: {topic}\napns-push-type: alert\n'
                       f'apns-priority: 10\napns-expiration: {int(time.time()) + ttl if ttl else 0}\n')
            try:
                r = subprocess.run(['curl', '-sS', '--http2', '-w', '\n%{http_code}', '-m', '10',
                                    '-H', '@-', '--data-binary', payload, url],
                                   input=headers, capture_output=True, text=True, timeout=15)
                body, _, code = r.stdout.rpartition('\n')
            except Exception as exc:
                log.warning('APNs: delivery failed (%s)', type(exc).__name__)
                continue
            try:
                reason = json.loads(body).get('reason', '') if body.strip() else ''
            except ValueError:
                reason = ''
            if code == '410' or reason in ('BadDeviceToken', 'Unregistered', 'DeviceTokenNotForTopic'):
                # пристрій більше не приймає сповіщень: прибираємо токен
                with get_connection() as conn:
                    conn.execute("DELETE FROM push_devices WHERE token = %s", (d['token'],))
            elif code != '200':
                log.warning('APNs: status %s %s', code, reason)


push_service = PushService()
