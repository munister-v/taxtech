"""Конфігурація навчального банку Kopiyka (з .env).

Усі гроші в цьому сервері віртуальні: валюта - навчальний токен TAX,
це пісочниця для дослідження edge/cloud-маршрутизації AI-задач.
"""
from pathlib import Path
import os
import re

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent

# .env шукаємо поруч із server/, а потім у поточній теці процесу
load_dotenv(BASE_DIR / '.env')
load_dotenv()

_default_db_path = BASE_DIR / 'database' / 'kopiyka_sandbox.db'
DATABASE_PATH = Path(os.getenv('KOPIYKA_DATABASE_PATH') or _default_db_path)
SCHEMA_PATH = BASE_DIR / 'database' / 'schema.sql'
SCHEMA_PG_PATH = BASE_DIR / 'database' / 'schema_pg.sql'

DATABASE_URL = os.getenv('DATABASE_URL', '').strip()
USE_PG = bool(DATABASE_URL)

SECRET_KEY = os.getenv('SECRET_KEY') or 'kopiyka-sandbox-dev-secret-key'
TOKEN_TTL_HOURS = int(os.getenv('TOKEN_TTL_HOURS') or '720')  # 30 днів за замовчуванням
DEBUG = (os.getenv('DEBUG') or '0') == '1'

# Публічна адреса банку для посилань перевірки в QR-кодах документів. Порожньо - адреса поточного запиту.
PUBLIC_BASE_URL = (os.getenv('PUBLIC_BASE_URL') or '').strip().rstrip('/')


def public_root(root: str | None = None) -> str:
    """Адреса банку в посиланнях для людей. Застосунок і магазин ще звертаються на bank.munister.com.ua,
    а в чеку, QR-коді та рахунку має стояти нове імʼя."""
    base = (PUBLIC_BASE_URL or root or 'https://bank.munister.com').rstrip('/')
    return re.sub(r'^https?://bank\.munister\.com(\.ua)?(?=$|/)', 'https://bank.munister.com', base)


# Базовий шлях при розміщенні за проксі (наприклад /kopiyka). За замовчуванням — корінь.
BASE_PATH = (os.getenv('BASE_PATH') or '').rstrip('/')

# Адреса та порт dev-сервера (start.py). Для доступу з фізичного iPhone у
# локальній мережі встановіть HOST=0.0.0.0.
HOST = os.getenv('HOST', '127.0.0.1').strip() or '127.0.0.1'
PORT = int(os.getenv('PORT') or '5050')

# Вхід через Apple: bundle id застосунку - одержувач (aud) identity token
APPLE_CLIENT_ID = os.getenv('APPLE_CLIENT_ID', 'com.eprisjournal.kopiyka').strip()
# Той самий вхід на сайті: Services ID з кабінету Apple. Порожньо - кнопки Apple на сайті немає.
APPLE_WEB_CLIENT_ID = (os.getenv('APPLE_WEB_CLIENT_ID') or '').strip()

# Вхід через Google: ідентифікатори клієнтів з Google Cloud Console (відкриті, секрету не треба).
# Порожньо - кнопки Google на цій платформі немає.
GOOGLE_WEB_CLIENT_ID = (os.getenv('GOOGLE_WEB_CLIENT_ID') or '').strip()
GOOGLE_IOS_CLIENT_ID = (os.getenv('GOOGLE_IOS_CLIENT_ID') or '').strip()

# Чи обов'язково підтвердити особу через Google або Apple:
#   off      - ні, кнопки лише як ще один спосіб увійти;
#   register - новий рахунок відкривається тільки через Google або Apple;
#   all      - ще й кожен старий обліковий запис має прив'язати Google або Apple, інакше рахунок закритий.
IDENTITY_POLICY = (os.getenv('IDENTITY_POLICY') or 'off').strip().lower()
if IDENTITY_POLICY not in {'off', 'register', 'all'}:
    raise RuntimeError(f"IDENTITY_POLICY має бути off, register або all, а не {IDENTITY_POLICY!r}")
if IDENTITY_POLICY != 'off' and not (GOOGLE_WEB_CLIENT_ID or APPLE_WEB_CLIENT_ID):
    raise RuntimeError('IDENTITY_POLICY увімкнено, а входу через Google чи Apple на сайті немає: увійти не зміг би ніхто')
# Кого правило не стосується: адреси або домени з @ на початку. Типово - згенеровані акаунти пісочниці.
IDENTITY_EXEMPT = tuple(x.strip().lower() for x in os.getenv('IDENTITY_EXEMPT', '@kopiyka.test').split(',') if x.strip())

# ── Віртуальна валюта ────────────────────────────────────────────────────────
# Код валюти навмисно НЕ з ISO 4217: TAX - токенізований атрибут лабораторії TaxTech, не гроші.
CURRENCY_CODE = 'TAX'
CURRENCY_LABEL = 'токени TAX'
ACCOUNT_PREFIX = 'KP-'           # номери рахунків: KP-100001, KP-100002, …

# Примітивний anti-bruteforce rate-limit для auth endpoints
AUTH_RATE_LIMIT_ENABLED = (os.getenv('AUTH_RATE_LIMIT_ENABLED', '1') == '1')
AUTH_RATE_WINDOW_SECONDS = int(os.getenv('AUTH_RATE_WINDOW_SECONDS', '60'))
AUTH_LOGIN_RATE_LIMIT = int(os.getenv('AUTH_LOGIN_RATE_LIMIT', '12'))
AUTH_REGISTER_RATE_LIMIT = int(os.getenv('AUTH_REGISTER_RATE_LIMIT', '8'))
ENABLE_RATE_LIMIT_IN_TESTS = (os.getenv('ENABLE_RATE_LIMIT_IN_TESTS', '0') == '1')

# Rate-limit для критичних фінансових mutation endpoint'ів
CRITICAL_RATE_LIMIT_WINDOW_SECONDS = int(os.getenv('CRITICAL_RATE_LIMIT_WINDOW_SECONDS', '60'))
CRITICAL_MONEY_RATE_LIMIT = int(os.getenv('CRITICAL_MONEY_RATE_LIMIT', '30'))

# Обов'язковий заголовок Idempotency-Key для monetary endpoint'ів
ENFORCE_IDEMPOTENCY_HEADERS = (os.getenv('ENFORCE_IDEMPOTENCY_HEADERS', '1') == '1')
ENFORCE_IDEMPOTENCY_IN_TESTS = (os.getenv('ENFORCE_IDEMPOTENCY_IN_TESTS', '0') == '1')

# Відновлення пароля: SMS і пошти в пісочниці немає, тож код показуємо у відповіді лише з цим прапорцем.
# На публічному сервері лишайте 0: тоді відновлення вимкнене, а не «код надіслано» в нікуди.
AUTH_RESET_SHOW_CODE = (os.getenv('AUTH_RESET_SHOW_CODE', '0') == '1')

# Демо-нарахування віртуальних надходжень (POST /api/payouts/demo-accrual).
ALLOW_DEMO_PAYOUT_ACCRUAL = (os.getenv('ALLOW_DEMO_PAYOUT_ACCRUAL', '0') == '1')

# ── Дослідницький API (/api/research/*) ─────────────────────────────────────
# Максимальний розмір тіла для /api/research/echo (оцінка пропускної здатності).
RESEARCH_ECHO_MAX_BYTES = int(os.getenv('RESEARCH_ECHO_MAX_BYTES') or str(5 * 1024 * 1024))

# Anthropic Messages API. Моделі ЗАФІКСОВАНІ заради відтворюваності
# експериментів — не замінюйте їх на «останню» версію посеред серії вимірювань.
ANTHROPIC_API_KEY = os.getenv('ANTHROPIC_API_KEY', '').strip()
LLM_MODEL_SMALL = os.getenv('LLM_MODEL_SMALL', '').strip() or 'claude-haiku-5-5'
LLM_MODEL_LARGE = os.getenv('LLM_MODEL_LARGE', '').strip() or 'claude-sonnet-5-5'
LLM_MAX_TOKENS = int(os.getenv('LLM_MAX_TOKENS') or '4096')
# Рівень зусиль моделі (output_config.effort): low|medium|high. Фіксований,
# щоб порівняння small/large були чесними між прогонами.
LLM_EFFORT = (os.getenv('LLM_EFFORT') or 'low').strip().lower()
LLM_TIMEOUT_SECONDS = float(os.getenv('LLM_TIMEOUT_SECONDS') or '60')
LLM_MAX_PROMPT_CHARS = int(os.getenv('LLM_MAX_PROMPT_CHARS') or '20000')
