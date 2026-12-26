"""Сервіс автентифікації та реєстрації."""
from __future__ import annotations

import hashlib
import secrets
import time
from datetime import datetime, timedelta, timezone

from .. import config
from ..config import ACCOUNT_PREFIX, CURRENCY_LABEL
from ..database import get_connection
from . import apple_auth, google_auth
from ..repositories.account_repository import AccountRepository
from ..repositories.feature_repository import FeatureRepository
from ..repositories.identity_repository import IdentityRepository
from ..repositories.user_repository import UserRepository
from ..utils.security import (
    generate_token, hash_password, token_expiration_iso, verify_password
)
from ..utils.validators import require_fields, validate_email, validate_password, validate_phone

RESET_TTL_SECONDS = 600     # код відновлення живе 10 хвилин
RESET_MAX_ATTEMPTS = 5      # після п'яти невірних спроб код згорає
CONFIRM_MAX_AGE_SECONDS = 300   # підтвердити платіж можна лише щойно отриманим токеном Google чи Apple

PROVIDERS = {'google': 'Google', 'apple': 'Apple'}
# Хто зареєструвався через Google або Apple, телефону не називав: у phone лежить службовий рядок, назовні він не йде.
_PHONE_STUBS = ('apple:', 'google:', 'none:')
# Пароля немає: рядок не схожий на жоден хеш, тож verify_password на ньому завжди каже «ні».
NO_PASSWORD = '!'


class IdentityError(ValueError):
    """Відмова з кодом, за яким клієнт вирішує, що показати далі."""

    def __init__(self, message: str, code: str, status: int, **data) -> None:
        super().__init__(message)
        self.code, self.status, self.data = code, status, data


def public_phone(phone) -> str:
    """Телефон для показу: службові рядки замість номера не показуємо."""
    phone = str(phone or '')
    return '' if phone.startswith(_PHONE_STUBS) else phone


def has_password(user) -> bool:
    """Чи є в людини пароль, який вона знає. Перші акаунти Apple мають випадковий, нікому не відомий."""
    return not (str(user.get('password_hash') or '').startswith(NO_PASSWORD)
                or str(user.get('phone') or '').startswith('apple:'))


def identity_exempt(email) -> bool:
    """Акаунти, яких правило про Google чи Apple не стосується (IDENTITY_EXEMPT)."""
    email = str(email or '').strip().lower()
    return any(email.endswith(x) if x.startswith('@') else email == x for x in config.IDENTITY_EXEMPT)


def _mask_contact(user) -> str:
    """Куди «надіслано» код: пошта або телефон, приховані посередині."""
    email = (user.get('email') or '').strip()
    if '@' in email:
        name, domain = email.split('@', 1)
        return f"{name[:2]}{'•' * max(1, len(name) - 2)}@{domain}"
    phone = public_phone(user.get('phone')).strip()
    if phone:
        return f"{phone[:4]}•••{phone[-2:]}"
    return 'ваш контакт'


class AuthService:
    def __init__(self) -> None:
        self.users = UserRepository()
        self.accounts = AccountRepository()
        self.features = FeatureRepository()
        self.identities = IdentityRepository()

    def _build_unique_account_number(self, user_id: int) -> str:
        base = f"{ACCOUNT_PREFIX}{100000 + int(user_id)}"
        if not self.accounts.get_account_by_number(base):
            return base
        for i in range(1, 1000):
            candidate = f"{base}-{i:03d}"
            if not self.accounts.get_account_by_number(candidate):
                return candidate
        raise ValueError('Не вдалося згенерувати унікальний номер рахунку.')

    def ensure_user_bank_account(self, user_id: int) -> tuple[dict, bool]:
        account = self.accounts.get_account_by_user_id(user_id)
        if account:
            return account, False

        account_number = self._build_unique_account_number(user_id)
        self.accounts.create_account(user_id, account_number)
        self.features.add_audit_log(
            user_id,
            'auto_account_link',
            f'Автоматично створено основний рахунок у пісочниці ({CURRENCY_LABEL}).',
        )
        account = self.accounts.get_account_by_user_id(user_id)
        if not account:
            raise ValueError('Не вдалося створити основний рахунок користувача.')
        return account, True

    # ── Реєстрація ────────────────────────────────────────────────────────────
    def register(self, data: dict, client_info: dict | None = None) -> dict:
        if config.IDENTITY_POLICY != 'off':
            # старі версії застосунку показують цей текст як є, тому в ньому сказано, що робити
            raise IdentityError('Новий рахунок відкривається через Google або Apple. Оновіть застосунок '
                                'або зайдіть на bank.munister.com.', 'identity_required', 403)
        require_fields(data, ['full_name', 'phone', 'email', 'password'])
        validate_phone(data['phone'])
        validate_email(data['email'])
        validate_password(data['password'])

        phone = data['phone'].strip()
        email = data['email'].strip().lower()

        if self.users.get_by_phone_or_email(phone) or self.users.get_by_phone_or_email(email):
            raise ValueError('Користувач з таким телефоном або email вже існує.')

        user_id = self.users.create_user(
            full_name=data['full_name'].strip(),
            phone=phone,
            email=email,
            password_hash=hash_password(data['password']),
        )
        self.ensure_user_bank_account(user_id)
        self.features.add_audit_log(user_id, 'register', 'Створено обліковий запис та рахунок у пісочниці (токени TAX).')
        return self.login({
            'identity': phone,
            'password': data['password'],
            'remember': data.get('remember', True),
        }, client_info=client_info)

    # ── Вхід ──────────────────────────────────────────────────────────────────
    def login(self, data: dict, client_info: dict | None = None) -> dict:
        require_fields(data, ['identity', 'password'])
        identity = data['identity'].strip()
        user = self.users.get_by_phone_or_email(identity)
        if not user or not verify_password(data['password'], user['password_hash']):
            raise ValueError('Невірні облікові дані.')

        return self._start_session(user, client_info, auth_method='password',
                                   remember=bool(data.get('remember', True)), audit='Успішний вхід у систему.')

    def _start_session(self, user, client_info: dict | None, *, auth_method: str, remember: bool, audit: str) -> dict:
        """Відкриває сесію для вже перевіреного користувача і формує відповідь входу."""
        # Видаляємо прострочені сесії цього користувача (cleanup)
        self.users.delete_expired_sessions(user['id'])
        account, auto_created = self.ensure_user_bank_account(user['id'])

        token = generate_token()
        client_info = client_info or {}
        self.users.create_session(
            user['id'],
            token,
            token_expiration_iso(),
            user_agent=client_info.get('user_agent', ''),
            ip_address=client_info.get('ip_address', ''),
            auth_method=auth_method,
            remembered=remember,
        )
        self.features.add_audit_log(user['id'], 'login', audit)

        bank_notice = None
        if auto_created:
            bank_notice = f'Рахунок у пісочниці створено автоматично ({CURRENCY_LABEL}).'
        return {
            'token': token,
            'user': {
                'id': user['id'],
                'full_name': user['full_name'],
                'phone': public_phone(user['phone']),
                'email': user['email'],
                'role': user['role'],
                'bank_account_linked': bool(account),
                'bank_account_number': account.get('account_number') if account else None,
            },
            'bank_notice': bank_notice,
            'link_required': self.link_required(user),
        }

    # ── Google і Apple: вхід, реєстрація, прив'язка ───────────────────────────
    @staticmethod
    def _verify(provider: str, data: dict, key_resolver=None) -> dict:
        """Перевіряє токен Google чи Apple і повертає його вміст."""
        token, nonce = str(data.get('identity_token') or ''), str(data.get('nonce') or '')
        if provider == 'google':
            audience = [x for x in (config.GOOGLE_WEB_CLIENT_ID, config.GOOGLE_IOS_CLIENT_ID) if x]
            return google_auth.verify_identity_token(token, nonce, audience=audience, key_resolver=key_resolver)
        if provider == 'apple':
            audience = [x for x in (config.APPLE_CLIENT_ID, config.APPLE_WEB_CLIENT_ID) if x]
            return apple_auth.verify_identity_token(token, nonce, audience=audience, key_resolver=key_resolver)
        raise ValueError('Невідомий спосіб входу.')

    def login_with_identity(self, provider: str, data: dict, client_info: dict | None = None, *, key_resolver=None) -> dict:
        """Вхід через Google чи Apple: знайому людину впускає, нову реєструє з рахунком у пісочниці.

        Якщо пошта з токена вже має рахунок із паролем, акаунти мовчки не зв'язуємо: адресу при старій
        реєстрації ніхто не перевіряв. Клієнт просить увійти паролем і прив'язує вхід у цій сесії, а хто
        забув пароль, забирає рахунок із claim=true - лише коли Google сам відповідає за цю адресу.
        """
        claims = self._verify(provider, data, key_resolver)
        title, subject = PROVIDERS[provider], str(claims['sub'])
        email = str(claims.get('email') or '').strip().lower()
        user, created = self.identities.find_user(provider, subject), False
        if not user and email:
            twin = self.users.get_by_phone_or_email(email)
            # старі версії застосунку не вміють прив'язувати: для них Apple, як і раніше, відкриває окремий акаунт
            if twin and (provider == 'google' or data.get('can_link')):
                can_claim = provider == 'google' and google_auth.owns_email(claims)
                if not (data.get('claim') and can_claim):
                    raise IdentityError(f'На цю пошту вже відкрито рахунок. Увійдіть паролем, і ми прив\'яжемо {title}.',
                                        'link_existing', 409, email=email, can_claim=can_claim)
                user = self._claim(twin, provider, subject, email)
        if not user:
            # ім'я Google підписує в самому токені, Apple віддає його клієнту лише раз
            name = str(claims.get('name') or data.get('full_name') or '')
            user, created = self._register_identity(provider, subject, email, name), True
        payload = self._start_session(user, client_info, auth_method=provider, remember=bool(data.get('remember', True)),
                                      audit=f'Вхід через {title}.')
        payload['created'] = created
        return payload

    def _register_identity(self, provider: str, subject: str, email: str, name: str):
        title = PROVIDERS[provider]
        key = f'{provider}:{subject}'
        contact = email
        if not email or self.users.get_by_phone_or_email(email):
            # пошти не дали або вона вже в іншому акаунті
            contact = f"{provider}-{hashlib.sha256(key.encode()).hexdigest()[:16]}@users.kopiyka.invalid"
        name = name.strip()[:120] or f'Користувач {title}'
        try:
            user_id = self.identities.create_user(
                full_name=name, phone=key, email=contact, password_hash=NO_PASSWORD,
                provider=provider, subject=subject, identity_email=email)
        except Exception:
            # подвійне натискання: другий запит програв унікальному ключу, акаунт уже створив перший
            user = self.identities.find_user(provider, subject)
            if user:
                return user
            raise
        self.ensure_user_bank_account(user_id)
        self.features.add_audit_log(user_id, 'register', f'Створено обліковий запис через {title} та рахунок у пісочниці.')
        return self.users.get_by_id(user_id)

    def _claim(self, user, provider: str, subject: str, email: str):
        """Власник пошти забирає рахунок без пароля. Старий пароль і сесії гасимо: їх міг завести хтось інший."""
        if any(r['provider'] == provider for r in self.identities.list_for_user(user['id'])):
            raise IdentityError(f'До цього рахунку прив\'язано інший {PROVIDERS[provider]}.', 'identity_taken', 409)
        self.identities.add(user['id'], provider, subject, email)
        self.users.update_password(user['id'], NO_PASSWORD)
        self.users.delete_all_sessions(user['id'])
        self.users.delete_passkeys(user['id'])
        self.features.add_audit_log(user['id'], 'identity_claim',
                                    f'Рахунок підтверджено через {PROVIDERS[provider]}; старий пароль і сесії скасовано.')
        return self.users.get_by_id(user['id'])

    def link_identity(self, user_id: int, provider: str, data: dict, *, key_resolver=None) -> dict:
        """Прив'язує Google чи Apple до облікового запису, в який уже ввійшли."""
        claims = self._verify(provider, data, key_resolver)
        title, subject = PROVIDERS[provider], str(claims['sub'])
        owner = self.identities.find_user(provider, subject)
        if owner and owner['id'] != user_id:
            raise IdentityError(f'Цей {title} уже прив\'язано до іншого рахунку.', 'identity_taken', 409)
        if not owner:
            if any(r['provider'] == provider for r in self.identities.list_for_user(user_id)):
                raise IdentityError(f'До цього рахунку прив\'язано інший {title}.', 'identity_taken', 409)
            self.identities.add(user_id, provider, subject, str(claims.get('email') or '').strip().lower())
            self.features.add_audit_log(user_id, 'identity_link', f'Прив\'язано {title}.')
        return self.identity_status(user_id)

    def unlink_identity(self, user_id: int, provider: str) -> dict:
        """Відв'язує Google чи Apple, якщо після цього лишається чим увійти."""
        if provider not in PROVIDERS:
            raise ValueError('Невідомий спосіб входу.')
        user = self.users.get_by_id(user_id)
        others = [r for r in self.identities.list_for_user(user_id) if r['provider'] != provider]
        must_keep = config.IDENTITY_POLICY == 'all' and not identity_exempt(user['email'])
        if not others and (must_keep or not has_password(user)):
            raise ValueError('Це єдине підтвердження вашого рахунку. Спершу прив\'яжіть інше.')
        if self.identities.remove(user_id, provider):
            if str(user['phone']).startswith(f'{provider}:'):
                # номер із phone теж прибираємо, інакше прив'язка повернеться при наступному запуску сервера
                self.users.update_phone(user_id, f'none:{secrets.token_hex(12)}')
                self.users.update_password(user_id, NO_PASSWORD)
            self.features.add_audit_log(user_id, 'identity_unlink', f'Відв\'язано {PROVIDERS[provider]}.')
        return self.identity_status(user_id)

    def identity_status(self, user_id: int) -> dict:
        user = self.users.get_by_id(user_id)
        linked = {r['provider']: str(r['email'] or '') for r in self.identities.list_for_user(user_id)}
        return {
            'linked': [{'provider': p, 'email': linked[p]} for p in PROVIDERS if p in linked],
            'has_password': has_password(user),
            'link_required': self.link_required({**user, 'has_identity': bool(linked)}),
        }

    def link_required(self, user) -> bool:
        """Чи закрито рахунок, доки людина не прив'яже Google або Apple."""
        if config.IDENTITY_POLICY != 'all' or identity_exempt(user.get('email')):
            return False
        linked = user.get('has_identity')
        return not (self.identities.list_for_user(user['id']) if linked is None else linked)

    def confirm_identity(self, user_id: int, data: dict, *, key_resolver=None) -> None:
        """Підтвердження дії замість пароля: щойно отриманий токен Google чи Apple саме цієї людини."""
        provider = str(data.get('provider') or '')
        claims = self._verify(provider, data, key_resolver)
        owner = self.identities.find_user(provider, str(claims['sub']))
        if not owner or owner['id'] != user_id:
            raise ValueError(f'Цей {PROVIDERS[provider]} не прив\'язано до вашого рахунку.')
        if time.time() - float(claims['iat']) > CONFIRM_MAX_AGE_SECONDS:
            raise ValueError('Підтвердження застаріло. Спробуйте ще раз.')

    # ── Видалення облікового запису ──────────────────────────────────────────
    def delete_account(self, user_id: int) -> None:
        """Видаляє користувача з усіма даними (рахунок, операції, картки, сесії) - вимога App Store."""
        self.users.delete_user(user_id)

    # ── Перевірка токену ──────────────────────────────────────────────────────
    def get_user_by_token(self, token: str):
        user = self.users.get_user_by_token(token)
        if not user:
            return None
        user = {**user, 'phone': public_phone(user['phone'])}
        expires_at_raw = user.get('expires_at', '')
        try:
            # PostgreSQL повертає datetime об'єкт, SQLite — рядок ISO
            if isinstance(expires_at_raw, datetime):
                expires_at = expires_at_raw
                if expires_at.tzinfo is None:
                    expires_at = expires_at.replace(tzinfo=timezone.utc)
            else:
                expires_at = datetime.fromisoformat(str(expires_at_raw))
                if expires_at.tzinfo is None:
                    expires_at = expires_at.replace(tzinfo=timezone.utc)
        except (ValueError, TypeError):
            self.users.delete_session(token)
            return None
        if expires_at < datetime.now(timezone.utc):
            self.users.delete_session(token)
            return None
        return user

    # ── Автооновлення сесії ───────────────────────────────────────────────────
    def refresh_session(self, old_token: str, user_id: int) -> str | None:
        """Продовжує поточну сесію без ротації токена.

        Це прибирає race-condition для паралельних запитів одним токеном:
        один запит не інвалідує токен для іншого запиту в цей же момент.
        """
        try:
            expires_at = token_expiration_iso()
            ok = self.users.update_session_expiry(old_token, expires_at)
            return old_token if ok else None
        except Exception:
            return None

    # ── Вихід ─────────────────────────────────────────────────────────────────
    def logout(self, token: str) -> None:
        self.users.delete_session(token)

    def list_sessions(self, user_id: int, current_token: str) -> list:
        sessions = self.users.list_sessions(user_id)
        current_fingerprint = 'sha256:' + hashlib.sha256(current_token.encode('utf-8')).hexdigest()
        result = []
        for s in sessions:
            d = dict(s)
            d['is_current'] = d.get('token') in (current_token, current_fingerprint)
            d.pop('token', None)  # don't expose token
            result.append(d)
        return result

    def revoke_other_sessions(self, user_id: int, current_token: str) -> int:
        return self.users.delete_other_sessions(user_id, current_token)

    def revoke_session(self, session_id: int, user_id: int) -> None:
        ok = self.users.delete_session_by_id(session_id, user_id)
        if not ok:
            raise ValueError('Сесію не знайдено.')

    # ── Відновлення пароля одноразовим кодом ──────────────────────────────────
    @staticmethod
    def _ensure_reset_schema(conn) -> None:
        conn.execute('''
            CREATE TABLE IF NOT EXISTS password_resets (
                reset_id VARCHAR(64) PRIMARY KEY,
                user_id INTEGER NOT NULL,
                code_hash VARCHAR(80) NOT NULL,
                attempts INTEGER NOT NULL DEFAULT 0,
                status VARCHAR(16) NOT NULL DEFAULT 'pending',
                expires_at VARCHAR(40) NOT NULL,
                created_at VARCHAR(40) NOT NULL
            )
        ''')

    @staticmethod
    def _code_hash(reset_id: str, code: str) -> str:
        return hashlib.sha256(f'{reset_id}:{code}'.encode('utf-8')).hexdigest()

    def request_password_reset(self, identity: str) -> dict:
        """Створює код відновлення. Код у базі лише як хеш; повертаємо його маршруту для показу в пісочниці."""
        identity = (identity or '').strip()
        if not identity:
            raise ValueError('Вкажіть телефон або пошту.')
        user = self.users.get_by_phone_or_email(identity)
        if not user:
            raise LookupError('Акаунт із такою поштою чи телефоном не знайдено.')
        if self.identities.list_for_user(user['id']):
            # код видно на екрані кожному, хто знає пошту: для підтвердженого рахунку це був би обхід Google і Apple
            raise ValueError('Цей рахунок підтверджено через Google або Apple. Увійдіть ними.')

        reset_id = secrets.token_hex(16)
        code = f'{secrets.randbelow(1_000_000):06d}'
        now = datetime.now(timezone.utc)
        with get_connection() as conn:
            self._ensure_reset_schema(conn)
            conn.execute(
                "UPDATE password_resets SET status = 'replaced' WHERE user_id = %s AND status = 'pending'",
                (user['id'],),
            )
            conn.execute(
                'INSERT INTO password_resets (reset_id, user_id, code_hash, expires_at, created_at)'
                ' VALUES (%s, %s, %s, %s, %s)',
                (reset_id, user['id'], self._code_hash(reset_id, code),
                 (now + timedelta(seconds=RESET_TTL_SECONDS)).isoformat(), now.isoformat()),
            )
        self.features.add_audit_log(user['id'], 'password_reset_request', 'Запит на відновлення пароля.')
        return {'reset_id': reset_id, 'code': code, 'sent_to': _mask_contact(user), 'expires_in': RESET_TTL_SECONDS}

    def reset_password(self, reset_id: str, code: str, new_password: str, client_info: dict | None = None) -> dict:
        """Перевіряє код, ставить новий пароль, закриває всі старі сесії й відкриває нову."""
        validate_password(new_password)
        reset_id = (reset_id or '').strip()
        code = (code or '').strip()
        # Помилку піднімаємо вже після виходу з транзакції: інакше відкат зітре лічильник спроб.
        error, user_id = None, None
        with get_connection() as conn:
            self._ensure_reset_schema(conn)
            row = conn.execute('SELECT * FROM password_resets WHERE reset_id = %s', (reset_id,)).fetchone()
            if not row or row['status'] != 'pending':
                error = 'Код уже використано або він недійсний. Запросіть новий.'
            elif datetime.now(timezone.utc) > datetime.fromisoformat(str(row['expires_at'])):
                conn.execute("UPDATE password_resets SET status = 'expired' WHERE reset_id = %s", (reset_id,))
                error = 'Час дії коду вийшов. Запросіть новий.'
            elif not secrets.compare_digest(row['code_hash'], self._code_hash(reset_id, code)):
                attempts = int(row['attempts'] or 0) + 1
                burned = attempts >= RESET_MAX_ATTEMPTS
                conn.execute(
                    'UPDATE password_resets SET attempts = %s, status = %s WHERE reset_id = %s',
                    (attempts, 'locked' if burned else 'pending', reset_id),
                )
                error = ('Забагато невірних спроб. Запросіть новий код.' if burned
                         else f'Невірний код. Лишилось спроб: {RESET_MAX_ATTEMPTS - attempts}.')
            else:
                conn.execute("UPDATE password_resets SET status = 'used' WHERE reset_id = %s", (reset_id,))
                user_id = int(row['user_id'])
        if error:
            raise ValueError(error)

        user = self.users.get_by_id(user_id)
        if not user:
            raise ValueError('Користувача не знайдено.')
        self.users.update_password(user_id, hash_password(new_password))
        self.users.delete_all_sessions(user_id)
        self.features.add_audit_log(user_id, 'password_reset', 'Пароль відновлено кодом; інші сесії завершено.')
        return self._start_session(user, client_info, auth_method='password', remember=True,
                                   audit='Вхід після відновлення пароля.')

    def change_password(self, user_id: int, old_password: str, new_password: str) -> None:
        validate_password(new_password)
        user = self.users.get_by_id(user_id)
        if not user:
            raise ValueError('Користувача не знайдено.')
        if not verify_password(old_password, user['password_hash']):
            raise ValueError('Поточний пароль невірний.')
        new_hash = hash_password(new_password)
        self.users.update_password(user_id, new_hash)
        self.features.add_audit_log(user_id, 'change_password', 'Пароль змінено.')
