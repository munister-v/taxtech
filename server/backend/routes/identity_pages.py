"""Дорога до Google чи Apple і назад для сайту: /auth/go відправляє, /auth/return приймає.

Кабінет і сторінка оплати відкривають /auth/go?provider=google&purpose=login&back=/#login і після повернення
читають результат із sessionStorage['tt-identity']. Чужих скриптів на сторінки банку не вантажимо: це
звичайний перехід на сторінку входу Google чи Apple, назад приходить підписаний токен, а перевіряє його
сервер (POST /api/auth/google | apple | identities/<provider>).
"""
from __future__ import annotations

import json
from pathlib import Path

from flask import Blueprint, Response, request

from .. import config
from ..i18n import current_lang

identity_pages_bp = Blueprint('identity_pages', __name__)

PAGE = Path(__file__).resolve().parent.parent / 'assets' / 'identity.html'

_TEXT = {
    'uk': {'wait': 'Секунду…', 'broken': 'Вхід перервався', 'again': 'Почніть вхід спочатку, це займе кілька секунд.', 'back': 'Повернутися до банку'},
    'en': {'wait': 'One moment…', 'broken': 'Sign-in was interrupted', 'again': 'Start again, it takes a few seconds.', 'back': 'Back to the bank'},
    'ru': {'wait': 'Секунду…', 'broken': 'Вход прервался', 'again': 'Начните вход сначала, это займёт несколько секунд.', 'back': 'Вернуться в банк'},
    'de': {'wait': 'Einen Moment…', 'broken': 'Die Anmeldung wurde unterbrochen', 'again': 'Beginnen Sie noch einmal, es dauert nur ein paar Sekunden.', 'back': 'Zurück zur Bank'},
    'it': {'wait': 'Un momento…', 'broken': "L'accesso si è interrotto", 'again': 'Ricomincia, bastano pochi secondi.', 'back': 'Torna alla banca'},
}


def _page(step: str, posted: dict | None = None) -> Response:
    lang = current_lang()
    data = {
        'step': step,
        'clients': {'google': config.GOOGLE_WEB_CLIENT_ID, 'apple': config.APPLE_WEB_CLIENT_ID},
        'posted': posted,
        'lang': lang,
        'text': _TEXT.get(lang, _TEXT['uk']),
    }
    # «<» екрануємо: значення прийшли ззовні й лежать усередині тега script
    blob = json.dumps(data, ensure_ascii=False).replace('<', '\\u003c').replace('\u2028', '\\u2028').replace('\u2029', '\\u2029')
    html = PAGE.read_text(encoding='utf-8').replace('__LANG__', lang).replace('__WAIT__', data['text']['wait']).replace('"__DATA__"', blob)
    resp = Response(html, mimetype='text/html')
    resp.headers['Cache-Control'] = 'no-store'
    resp.headers['Referrer-Policy'] = 'no-referrer'
    resp.headers['X-Robots-Tag'] = 'noindex'
    return resp


@identity_pages_bp.get('/auth/go')
def go():
    return _page('go')


@identity_pages_bp.get('/auth/return')
def back_from_google():
    """Google повертає токен після #: до сервера він не доходить, його читає сама сторінка."""
    return _page('return')


@identity_pages_bp.post('/auth/return')
def back_from_apple():
    """Apple повертає токен формою (інакше не віддає ні пошти, ні імені)."""
    form = request.form
    return _page('return', {k: form.get(k, '')[:8000] for k in ('id_token', 'state', 'error', 'user')})
