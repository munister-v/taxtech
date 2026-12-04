"""Пуш-сповіщення через APNs: пристрої користувача й надсилання.

Пристрій реєструє свій APNs-токен після входу (POST /api/push/devices). Сервер шле на нього:
  - запит підтвердити платіж 3-D Secure (категорія TDS_CONFIRM, кнопки «Підтвердити» / «Відхилити»);
  - повідомлення про новий вхід в акаунт (категорія SIGN_IN).

Ключ APNs (.p8) лежить лише на сервері: APNS_KEY_PATH, APNS_KEY_ID, APNS_TEAM_ID, APNS_TOPIC.
Без них надсилання тихо пропускається - підтвердження в застосунку й код працюють і так.
Сам ключ, JWT і токени пристроїв ніколи не пишемо в журнал.
"""
from __future__ import annotations

import json
import logging
import os
import subprocess
import threading
import time
from typing import Optional

import jwt

from ..database import get_connection

log = logging.getLogger(__name__)

_ENVS = ('production', 'sandbox')
_HOSTS = {'production': 'https://api.push.apple.com', 'sandbox': 'https://api.sandbox.push.apple.com'}
_MAX_DEVICES = 10


class PushService:
    def __init__(self) -> None:
        self._ready = False
        self._jwt: Optional[str] = None
        self._jwt_at = 0.0
        self._lock = threading.Lock()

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
        self._ready = True

    @staticmethod
    def _valid_token(token: str) -> bool:
        return 32 <= len(token) <= 200 and all(c in '0123456789abcdefABCDEF' for c in token)

    def register(self, user_id: int, token: str, env: str) -> None:
        token = (token or '').strip()
        if not self._valid_token(token):
            raise ValueError('Некоректний токен пристрою.')
        if env not in _ENVS:
            raise ValueError('Середовище: production або sandbox.')
        self._ensure_schema()
        now = time.time()
        with get_connection() as conn:
            # токен належить одному пристрою: після зміни акаунта на телефоні він переходить до нового власника
            conn.execute("DELETE FROM push_devices WHERE token = %s", (token,))
            conn.execute("INSERT INTO push_devices (token, user_id, env, created, seen) VALUES (%s, %s, %s, %s, %s)",
                         (token, user_id, env, now, now))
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
            rows = conn.execute("SELECT token, env FROM push_devices WHERE user_id = %s", (user_id,)).fetchall()
        return [dict(r) for r in rows]

    def forget_user(self, user_id: int) -> None:
        self._ensure_schema()
        with get_connection() as conn:
            conn.execute("DELETE FROM push_devices WHERE user_id = %s", (user_id,))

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
        """Ставить пуш у чергу на всі пристрої користувача. Повертає, скільки пристроїв отримають.

        Текст перекладає сам телефон: key - ключ у Localizable.strings застосунку
        (`<key>_TITLE` і `<key>_BODY`), args - підстановки в тіло.
        """
        targets = [d for d in self.devices(user_id) if d['token'] != exclude]
        if not targets or not self.configured():
            return 0
        alert = {'title-loc-key': f'{key}_TITLE', 'loc-key': f'{key}_BODY', 'loc-args': [str(a) for a in args]}
        payload = {'aps': {'alert': alert, 'sound': 'default', 'category': category,
                           'interruption-level': 'time-sensitive'}}
        payload.update(data or {})
        threading.Thread(target=self._deliver, args=(targets, json.dumps(payload, ensure_ascii=False)), daemon=True).start()
        return len(targets)

    def _deliver(self, targets: list[dict], payload: str) -> None:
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
                       'apns-priority: 10\napns-expiration: 0\n')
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
