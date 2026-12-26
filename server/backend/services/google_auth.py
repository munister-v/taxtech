"""Вхід через Google: перевірка ID token (JWT, RS256) за публічними ключами Google.

Токен отримує клієнт (кнопка Google у браузері або системне вікно входу на iPhone), сервер лише
перевіряє його. Секрету клієнта сервер не має й не потребує: усі ідентифікатори тут відкриті.
"""
from __future__ import annotations

import hashlib
from typing import Callable, Sequence

import jwt
from jwt import PyJWKClient

GOOGLE_ISSUERS = ('https://accounts.google.com', 'accounts.google.com')
GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs'

_jwks: PyJWKClient | None = None


def _google_key(token: str):
    """Ключ підпису з JWKS Google; PyJWKClient кешує набір ключів на годину."""
    global _jwks
    if _jwks is None:
        _jwks = PyJWKClient(GOOGLE_JWKS_URL, cache_keys=True, lifespan=3600)
    return _jwks.get_signing_key_from_jwt(token).key


def verify_identity_token(
    token: str,
    raw_nonce: str,
    *,
    audience: Sequence[str],
    key_resolver: Callable[[str], object] | None = None,
) -> dict:
    """Перевіряє підпис, видавця, одержувача (наш вебклієнт або iPhone), строк дії й nonce.

    nonce працює як у вході через Apple: у запиті до Google лежить SHA-256, серверу клієнт шле «сирий».
    """
    if not token or not raw_nonce:
        raise ValueError('Не передано токен Google.')
    if not audience:
        raise ValueError('Вхід через Google на цьому сервері не налаштовано.')
    try:
        claims = jwt.decode(
            token,
            (key_resolver or _google_key)(token),
            algorithms=['RS256'],
            audience=list(audience),
            options={'require': ['exp', 'iat', 'iss', 'aud', 'sub']},
            leeway=30,   # годинник сервера може трохи відставати від Google
        )
    except jwt.PyJWTError as exc:
        raise ValueError('Токен Google не пройшов перевірку.') from exc
    except Exception as exc:  # мережа до Google, невідомий kid тощо
        raise ValueError('Не вдалося перевірити токен Google.') from exc

    if claims.get('iss') not in GOOGLE_ISSUERS:
        raise ValueError('Токен Google не пройшов перевірку.')
    if claims.get('nonce') != hashlib.sha256(raw_nonce.encode()).hexdigest():
        raise ValueError('Токен Google не пройшов перевірку.')
    return claims


def owns_email(claims: dict) -> bool:
    """Чи можна вірити, що пошта в токені справді належить цій людині.

    Google відповідає за адресу лише у двох випадках: це @gmail.com або робочий домен Google (є hd).
    Інша адреса колись підтверджувалась, але могла вже змінити власника.
    """
    email = str(claims.get('email') or '').strip().lower()
    verified = claims.get('email_verified') in (True, 'true')
    return verified and (email.endswith('@gmail.com') or bool(claims.get('hd')))
