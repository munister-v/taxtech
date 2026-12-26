"""Маршрути автентифікації — реєстрація, вхід, вихід, сесії, пароль.

Усі кінцеві точки знаходяться за префіксом /api/auth.
Захист від перебору: rate_limit декоратор з різними ключами для входу
(IP + identity) та реєстрації (тільки IP), щоб зловмисник не міг
підбирати пароль або масово реєструвати акаунти.
"""
from __future__ import annotations

import secrets

from flask import Blueprint, jsonify, request, g

# Ліміти з конфіга: скільки запитів за вікно, ширина вікна в секундах
from ..config import AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, AUTH_REGISTER_RATE_LIMIT
from ..config import AUTH_RESET_SHOW_CODE, TOKEN_TTL_HOURS
from ..services.push_service import push_service
from .. import config
from ..services.auth_service import AuthService, IdentityError   # вся бізнес-логіка автентифікації
from .helpers import _cfg_bool, api_error, auth_required, rate_limit  # спільні декоратори та утиліти

# Blueprint реєструє всі маршрути цього модуля під /api/auth
auth_bp = Blueprint('auth', __name__, url_prefix='/api/auth')
auth_service = AuthService()   # singleton-сервіс, безпечний для спільного використання у Flask

AUTH_COOKIE_SECURE = '__Host-kp_session'
AUTH_COOKIE_LOCAL = 'kp_session'
CSRF_COOKIE = 'kp_csrf'


def _is_secure_request() -> bool:
    return (request.headers.get('X-Forwarded-Proto') or request.scheme).split(',')[0].strip() == 'https'


def _client_context() -> dict:
    return {
        'ip_address': _auth_client_ip(),
        'user_agent': (request.headers.get('User-Agent') or '')[:500],
    }


def set_auth_cookies(response, token: str, remember: bool = True):
    """Create an HttpOnly browser session and a double-submit CSRF token."""
    secure = _is_secure_request()
    cookie_name = AUTH_COOKIE_SECURE if secure else AUTH_COOKIE_LOCAL
    max_age = TOKEN_TTL_HOURS * 3600 if remember else None
    response.set_cookie(
        cookie_name, token, max_age=max_age, secure=secure, httponly=True,
        samesite='Lax', path='/',
    )
    response.set_cookie(
        CSRF_COOKIE, secrets.token_urlsafe(32), max_age=max_age, secure=secure,
        httponly=False, samesite='Lax', path='/',
    )
    return response


def clear_auth_cookies(response):
    for name in (AUTH_COOKIE_SECURE, AUTH_COOKIE_LOCAL, CSRF_COOKIE):
        response.delete_cookie(name, path='/', secure=name.startswith('__Host-'), samesite='Lax')
    return response


def _browser_auth_response(payload: dict, *, remember: bool, use_cookie: bool):
    token = payload.get('token', '')
    public_payload = dict(payload)
    if use_cookie:
        public_payload.pop('token', None)
        public_payload['cookie_auth'] = True
    response = jsonify({'ok': True, 'data': public_payload})
    return set_auth_cookies(response, token, remember)


# ── Допоміжні функції для rate-limiting ─────────────────────────────────────

def _auth_client_ip() -> str:
    """Повертає реальний IP клієнта навіть за реверс-проксі (nginx).

    X-Forwarded-For може містити ланцюжок IP через коми (клієнт, проміжні проксі),
    беремо лише перший — це і є оригінальний клієнт. Обрізаємо до 80 символів,
    щоб захиститись від навмисно довгого заголовку.
    """
    # nginx sets X-Real-IP to the connecting address and *appends* it to X-Forwarded-For, so the first
    # X-Forwarded-For entry is whatever the client sent: trusting it let anyone dodge the login limits.
    real = (request.headers.get('X-Real-IP') or '').strip()
    if real:
        return real[:80]
    xff = (request.headers.get('X-Forwarded-For') or '').strip()
    if xff:
        return xff.split(',')[-1].strip()[:80]
    return (request.remote_addr or 'unknown')[:80]


def _login_rate_key() -> str:
    """Ключ обмеження для входу: IP + identity (телефон або email).

    Комбінований ключ дозволяє блокувати і атаку на конкретний акаунт з одного IP,
    і спред-атаку (багато різних акаунтів з одного IP блокується по IP-частині).
    """
    data = request.get_json(silent=True) or {}
    identity = (data.get('identity') or '').strip().lower()[:80]   # нормалізуємо до нижнього регістру
    return f'auth:login:{_auth_client_ip()}:{identity}'             # namespace:action:ip:identity


def _identity_rate_key() -> str:
    """Ключ для входу через Google чи Apple: identity тут немає, лишається IP."""
    return f'auth:identity:{_auth_client_ip()}'


def _identity_error(exc: Exception, status: int):
    if isinstance(exc, IdentityError):
        return api_error(str(exc), exc.status, code=exc.code, data=exc.data)
    return api_error(str(exc), status)


def _register_rate_key() -> str:
    """Ключ обмеження для реєстрації: лише IP (identity ще не відома)."""
    return f'auth:register:{_auth_client_ip()}'


# ── Реєстрація нового користувача ───────────────────────────────────────────

@auth_bp.post('/register')
@rate_limit(AUTH_REGISTER_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_register_rate_key)
def register():
    """POST /api/auth/register — створити новий акаунт.

    Вся валідація і хешування пароля — в auth_service.register().
    При перевищенні ліміту rate_limit поверне 429 автоматично.
    """
    try:
        data = request.get_json(force=True)
        payload = auth_service.register(data, client_info=_client_context())
        return _browser_auth_response(
            payload,
            remember=bool(data.get('remember', True)),
            use_cookie=bool(data.get('use_cookie', False)),
        )
    except Exception as exc:
        return _identity_error(exc, 400)   # перетворює виняток на {ok: false, error: "..."} + HTTP 400


def _notify_sign_in(payload: dict) -> None:
    """Сповіщення на вже зареєстровані пристрої: в акаунт щойно увійшли. Збій пушу вхід не ламає."""
    try:
        uid = int((payload.get('user') or {}).get('id'))
        ua = (request.headers.get('User-Agent') or '')
        device = 'iPad' if 'iPad' in ua else ('iPhone' if 'iPhone' in ua or 'CFNetwork' in ua else 'Web')
        push_service.send(uid, 'PUSH_SIGNIN', [device], 'SIGN_IN')
    except Exception:
        pass


# ── Вхід (логін) ─────────────────────────────────────────────────────────────

@auth_bp.post('/login')
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_login_rate_key)
def login():
    """POST /api/auth/login — автентифікація, повертає session token.

    Помилки автентифікації повертаємо з кодом 401 (Unauthorized), а не 400,
    щоб клієнт міг розрізнити «неправильний пароль» і «некоректний запит».
    """
    try:
        data = request.get_json(force=True)
        payload = auth_service.login(data, client_info=_client_context())
        _notify_sign_in(payload)
        return _browser_auth_response(
            payload,
            remember=bool(data.get('remember', True)),
            use_cookie=bool(data.get('use_cookie', False)),
        )
    except Exception as exc:
        return api_error(str(exc), 401)   # 401 = невірні облікові дані


# ── Google і Apple: вхід, реєстрація, прив'язка ─────────────────────────────

@auth_bp.get('/providers')
def providers():
    """GET /api/auth/providers — чим можна увійти на цьому сервері та чи обов'язкове підтвердження особи.

    Ідентифікатори клієнтів відкриті: вони й так видні в адресі сторінки входу Google та Apple.
    """
    return jsonify({'ok': True, 'data': {
        'google': {'web': config.GOOGLE_WEB_CLIENT_ID, 'ios': config.GOOGLE_IOS_CLIENT_ID},
        'apple': {'web': config.APPLE_WEB_CLIENT_ID, 'ios': config.APPLE_CLIENT_ID},
        'policy': config.IDENTITY_POLICY,
    }})


def _identity_login(provider: str):
    try:
        data = request.get_json(force=True) or {}
        payload = auth_service.login_with_identity(provider, data, client_info=_client_context())
        _notify_sign_in(payload)
        return _browser_auth_response(payload, remember=bool(data.get('remember', True)),
                                      use_cookie=bool(data.get('use_cookie', False)))
    except Exception as exc:
        return _identity_error(exc, 401)


@auth_bp.post('/google')
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_identity_rate_key)
def google_login():
    """POST /api/auth/google — вхід або реєстрація через Google.

    Body: { identity_token, nonce, full_name?, claim? } - nonce тут «сирий», у токені лежить його SHA-256.
    409 link_existing: на цю пошту вже є рахунок; claim=true забирає його, якщо Google відповідає за адресу.
    """
    return _identity_login('google')


@auth_bp.post('/apple')
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_identity_rate_key)
def apple_login():
    """POST /api/auth/apple — вхід або реєстрація через Sign in with Apple (застосунок і сайт).

    Body: { identity_token, nonce, full_name?, can_link? }
    """
    return _identity_login('apple')


@auth_bp.get('/identities')
@auth_required
def identities():
    """GET /api/auth/identities — що прив'язано, чи є пароль і чи закрито рахунок до прив'язки."""
    return jsonify({'ok': True, 'data': auth_service.identity_status(g.current_user['id'])})


@auth_bp.post('/identities/<provider>')
@auth_required
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_identity_rate_key)
def link_identity(provider: str):
    """POST /api/auth/identities/{google|apple} — прив'язати до поточного облікового запису."""
    try:
        data = request.get_json(force=True) or {}
        return jsonify({'ok': True, 'data': auth_service.link_identity(g.current_user['id'], provider, data)})
    except Exception as exc:
        return _identity_error(exc, 400)


@auth_bp.delete('/identities/<provider>')
@auth_required
def unlink_identity(provider: str):
    """DELETE /api/auth/identities/{google|apple} — відв'язати, якщо лишається чим увійти."""
    try:
        return jsonify({'ok': True, 'data': auth_service.unlink_identity(g.current_user['id'], provider)})
    except Exception as exc:
        return _identity_error(exc, 400)


# ── Видалення облікового запису ──────────────────────────────────────────────

@auth_bp.delete('/account')
@auth_required
def delete_account():
    """DELETE /api/auth/account — назавжди видалити акаунт і всі його дані."""
    try:
        push_service.forget_user(int(g.current_user['id']))
        auth_service.delete_account(g.current_user['id'])
        return clear_auth_cookies(jsonify({'ok': True, 'message': 'Обліковий запис видалено.'}))
    except Exception as exc:
        return api_error(str(exc))


# ── Вихід (logout) ───────────────────────────────────────────────────────────

@auth_bp.post('/logout')
@auth_required   # декоратор перевіряє Bearer-токен і кладе user у g.current_user
def logout():
    """POST /api/auth/logout — знищити поточну сесію.

    Токен сесії береться із g.current_token (встановлюється декоратором auth_required).
    Після видалення сесії повторний запит з тим самим токеном дасть 401.
    """
    try:
        auth_service.logout(g.current_token)   # видаляємо рядок з таблиці sessions
        return clear_auth_cookies(jsonify({'ok': True, 'message': 'Сесію завершено.'}))
    except Exception as exc:
        return api_error(str(exc))


# ── Профіль поточного користувача ────────────────────────────────────────────

@auth_bp.get('/me')
@auth_required
def me():
    """GET /api/auth/me — дані поточного авторизованого користувача.

    Також автоматично створює рахунок у пісочниці, якщо його ще немає
    (наприклад, для користувачів, створених напряму в БД сид-скриптом).
    """
    try:
        user = g.current_user   # об'єкт вже прочитаний декоратором auth_required
        # ensure_user_bank_account повертає (account, auto_created) —
        # auto_created=True значить рахунок щойно створено автоматично
        account, auto_created = auth_service.ensure_user_bank_account(user['id'])
        return jsonify({'ok': True, 'data': {
            'id':               user['id'],
            'full_name':        user['full_name'],
            'phone':            user['phone'],
            'email':            user['email'],
            'role':             user['role'],
            'bank_account_linked':  bool(account),         # True якщо рахунок існує
            'bank_account_number':  account.get('account_number') if account else None,
            # банківський рахунок створено автоматично — попереджаємо UI
            'bank_notice': 'Рахунок у пісочниці створено автоматично (токени TAX).' if auto_created else None,
            'link_required': auth_service.link_required(user),
        }})
    except Exception as exc:
        return api_error(str(exc))


@auth_bp.post('/browser-session')
@auth_required
def create_browser_session():
    """Migrate an existing Bearer session into an HttpOnly browser cookie."""
    data = request.get_json(silent=True) or {}
    response = jsonify({'ok': True, 'data': {'cookie_auth': True}})
    return set_auth_cookies(response, g.current_token, bool(data.get('remember', True)))


# ── Управління сесіями (список активних, відкликання) ────────────────────────

@auth_bp.get('/sessions')
@auth_required
def list_sessions():
    """GET /api/auth/sessions — список активних сесій поточного користувача.

    Корисно для UI «Де я авторизований» — показати пристрої/браузери з датою.
    Поточний токен передається, щоб позначити «активну» сесію в списку.
    """
    try:
        data = auth_service.list_sessions(g.current_user['id'], g.current_token)
        return jsonify({'ok': True, 'data': data})
    except Exception as exc:
        return api_error(str(exc))


@auth_bp.delete('/sessions/<int:session_id>')
@auth_required
def revoke_session(session_id: int):
    """DELETE /api/auth/sessions/{id} — відкликати конкретну сесію (вихід на іншому пристрої).

    Користувач може відкликати лише свої сесії — перевірка user_id відбувається
    всередині auth_service.revoke_session. Якщо сесія чужа або не знайдена — 404.
    """
    try:
        auth_service.revoke_session(session_id, g.current_user['id'])
        return jsonify({'ok': True})
    except Exception as exc:
        return api_error(str(exc), 404)   # 404: сесія не знайдена або чужа


@auth_bp.delete('/sessions')
@auth_required
def revoke_other_sessions():
    """DELETE /api/auth/sessions - keep this device, sign out everywhere else."""
    try:
        revoked = auth_service.revoke_other_sessions(g.current_user['id'], g.current_token)
        return jsonify({'ok': True, 'data': {'revoked': revoked}})
    except Exception as exc:
        return api_error(str(exc))


# ── Зміна пароля ─────────────────────────────────────────────────────────────

@auth_bp.put('/password')
@auth_required
def change_password():
    """PUT /api/auth/password — змінити пароль поточного користувача.

    Body: { old_password, new_password }
    Перевірка старого пароля захищає від зміни пароля при викраденні токена:
    зловмисник без знання старого пароля не зможе заблокувати справжнього власника.
    """
    try:
        data = request.get_json(force=True)
        old_password = (data.get('old_password') or '').strip()
        new_password = (data.get('new_password') or '').strip()
        if not old_password or not new_password:
            # обидва поля обов'язкові — відмовляємо до виклику сервісу
            return api_error('Потрібно вказати поточний та новий пароль.')
        auth_service.change_password(g.current_user['id'], old_password, new_password)
        return jsonify({'ok': True, 'message': 'Пароль успішно змінено.'})
    except Exception as exc:
        return api_error(str(exc))


# ── Відновлення пароля ──────────────────────────────────────────────────────

def _reset_rate_key() -> str:
    data = request.get_json(silent=True) or {}
    identity = (data.get('identity') or data.get('reset_id') or '').strip().lower()[:80]
    return f'auth:reset:{_auth_client_ip()}:{identity}'


@auth_bp.post('/password/forgot')
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_reset_rate_key)
def forgot_password():
    """POST /api/auth/password/forgot — одноразовий код для нового пароля.

    Body: { identity }. Доставки SMS/пошти в пісочниці немає: код повертаємо як demo_code
    лише з AUTH_RESET_SHOW_CODE=1, інакше відновлення вимкнене (503), щоб не обіцяти листа, якого не буде.
    """
    if not _cfg_bool('AUTH_RESET_SHOW_CODE', AUTH_RESET_SHOW_CODE):
        return api_error('Відновлення пароля на цьому сервері вимкнене. Зверніться до адміністратора лабораторії.', 503)
    try:
        data = request.get_json(force=True) or {}
        out = auth_service.request_password_reset(data.get('identity', ''))
        return jsonify({'ok': True, 'data': {
            'reset_id': out['reset_id'],
            'sent_to': out['sent_to'],
            'expires_in': out['expires_in'],
            'demo_code': out['code'],
        }})
    except LookupError as exc:
        return api_error(str(exc), 404)
    except Exception as exc:
        return api_error(str(exc))


@auth_bp.post('/password/reset')
@rate_limit(AUTH_LOGIN_RATE_LIMIT, AUTH_RATE_WINDOW_SECONDS, key_func=_reset_rate_key)
def reset_password():
    """POST /api/auth/password/reset — { reset_id, code, new_password } → нова сесія, старі закрито."""
    if not _cfg_bool('AUTH_RESET_SHOW_CODE', AUTH_RESET_SHOW_CODE):
        return api_error('Відновлення пароля на цьому сервері вимкнене.', 503)
    try:
        data = request.get_json(force=True) or {}
        payload = auth_service.reset_password(
            data.get('reset_id', ''), data.get('code', ''), (data.get('new_password') or '').strip(),
            client_info=_client_context(),
        )
        return _browser_auth_response(payload, remember=True, use_cookie=bool(data.get('use_cookie', False)))
    except Exception as exc:
        return api_error(str(exc))
