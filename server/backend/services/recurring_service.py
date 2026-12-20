"""Регулярні платежі: розклад, списання й результат кожного разу.

Списання запускає таймер systemd (deploy/kopiyka-recurring.timer -> scripts/run_recurring.py).
Гроші йдуть тим самим шляхом, що й звичайний переказ: антифрод, атомарне списання, журнал, ліміт бюджету.

Чому двічі не спишеться:
  * на кожну дату платежу є один рядок recurring_runs (UNIQUE), і він з'являється в одній транзакції
    з перенесенням next_run_date на наступну дату;
  * спробу забирає лише один процес (UPDATE з перевіркою лічильника attempts);
  * після збою посеред платежу спершу шукаємо вже проведену операцію, а тоді пробуємо знову.

Пропущені дати (сервер стояв, платіж був на паузі) не наздоганяємо: спишеться щонайбільше один раз.
"""
from __future__ import annotations

import calendar
import logging
import time
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from ..config import USE_PG
from ..database import get_connection
from ..repositories.account_repository import AccountRepository
from ..repositories.feature_repository import FeatureRepository
from .account_service import AccountService

log = logging.getLogger(__name__)

KYIV = ZoneInfo('Europe/Kyiv')
FREQUENCIES = ('daily', 'weekly', 'biweekly', 'monthly', 'quarterly')
RUN_FROM_HOUR = 9          # раніше дев'ятої ранку за Києвом не списуємо
RETRY_SECONDS = 3600       # бракує коштів - пробуємо щогодини до кінця дня
STALE_SECONDS = 600        # спроба, що висить довше, обірвалася
AGAIN_TODAY = 'Спробуємо ще раз сьогодні'   # окремим рядком: переклад шукає частини між « · »
_DAYS = {'daily': 1, 'weekly': 7, 'biweekly': 14}
_MONTHS = {'monthly': 1, 'quarterly': 3}


def parse_day(value) -> date:
    return date.fromisoformat(str(value)[:10])


def next_after(day: date, frequency: str, anchor: int, today: date) -> date:
    """Перша дата за розкладом, пізніша за today. anchor - число місяця: 31-ше не сповзає на 28-ме назавжди."""
    if frequency in _DAYS:
        step = _DAYS[frequency]
        return day + timedelta(days=step * max(1, (today - day).days // step + 1))
    step = _MONTHS.get(frequency, 1)
    months = day.year * 12 + day.month - 1
    while True:
        months += step
        year, month = months // 12, months % 12 + 1
        candidate = date(year, month, min(anchor, calendar.monthrange(year, month)[1]))
        if candidate > today:
            return candidate


class RecurringService:
    def __init__(self) -> None:
        self._ready = False
        self._features = FeatureRepository()
        self._accounts = AccountRepository()

    def ensure_schema(self) -> None:
        if self._ready:
            return
        pk = 'SERIAL PRIMARY KEY' if USE_PG else 'INTEGER PRIMARY KEY AUTOINCREMENT'
        with get_connection() as conn:
            conn.execute(f"""
                CREATE TABLE IF NOT EXISTS recurring_runs (
                    id {pk},
                    recurring_id INTEGER NOT NULL REFERENCES recurring_transactions(id) ON DELETE CASCADE,
                    due_date VARCHAR(10) NOT NULL,
                    run_day VARCHAR(10) NOT NULL,
                    status VARCHAR(16) NOT NULL DEFAULT 'pending',
                    attempts INTEGER NOT NULL DEFAULT 0,
                    next_try DOUBLE PRECISION NOT NULL DEFAULT 0,
                    claimed_at DOUBLE PRECISION NOT NULL DEFAULT 0,
                    error TEXT NOT NULL DEFAULT '',
                    UNIQUE (recurring_id, due_date)
                )""")
        try:
            with get_connection() as conn:
                conn.execute(f'ALTER TABLE recurring_transactions ADD COLUMN {"IF NOT EXISTS " if USE_PG else ""}anchor_day INTEGER')
        except Exception as exc:
            if 'duplicate column' not in str(exc).lower():   # SQLite: колонка вже є
                raise
        self._ready = True

    # ── Керування (API) ───────────────────────────────────────────────────────

    def create(self, user_id: int, title: str, amount: float, recipient: str | None, description: str,
               frequency: str, first: str, today: date | None = None) -> int:
        self.ensure_schema()
        today = today or datetime.now(KYIV).date()
        if len(title) > 80:
            raise ValueError('Назва - до 80 символів.')
        if frequency not in FREQUENCIES:
            raise ValueError('Невідома періодичність платежу.')
        try:
            day = date.fromisoformat(first)
        except ValueError:
            raise ValueError('Некоректна дата першого платежу.') from None
        # у браузера за океаном «сьогодні» може бути ще вчорашнім днем за Києвом
        if day < today - timedelta(days=1):
            raise ValueError('Дата першого платежу вже минула.')
        if day > today + timedelta(days=366 * 5):
            raise ValueError('Некоректна дата першого платежу.')
        day = max(day, today)
        if not recipient:
            raise ValueError('Вкажіть рахунок отримувача.')
        target = self._accounts.get_account_by_number(recipient)
        if not target:
            raise ValueError('Рахунок отримувача не знайдено.')
        if int(target['user_id']) == int(user_id):
            raise ValueError('Неможливо переказати кошти на власний рахунок.')
        rec_id = self._features.create_recurring(user_id, title, round(amount, 2), 'transfer', recipient,
                                                 description, frequency, day.isoformat())
        with get_connection() as conn:
            conn.execute('UPDATE recurring_transactions SET anchor_day = %s WHERE id = %s', (day.day, rec_id))
        return rec_id

    def list(self, user_id: int) -> list[dict]:
        """Платежі користувача; last - чим закінчився останній раз (hint перекладається мовою запиту)."""
        self.ensure_schema()
        rows = [dict(r) for r in self._features.list_recurring(user_id)]
        with get_connection() as conn:
            runs = conn.execute(
                'SELECT r.* FROM recurring_runs r JOIN recurring_transactions t ON t.id = r.recurring_id '
                'WHERE t.user_id = %s ORDER BY r.id', (user_id,)).fetchall()
        last = {int(r['recurring_id']): r for r in runs}
        for row in rows:
            run = last.get(int(row['id']))
            row['next_run_date'] = str(row['next_run_date'])[:10]
            row['last'] = {'status': run['status'], 'date': run['run_day'], 'hint': run['error']} if run else None
        return rows

    def toggle(self, user_id: int, recurring_id: int, is_active: bool | None, today: date | None = None) -> bool:
        """Пауза чи продовження; None - перемкнути (так надсилає застосунок iOS)."""
        self.ensure_schema()
        today = today or datetime.now(KYIV).date()
        with get_connection() as conn:
            row = conn.execute('SELECT * FROM recurring_transactions WHERE id = %s AND user_id = %s',
                               (recurring_id, user_id)).fetchone()
            if not row:
                raise ValueError('Запис не знайдено.')
            active = (not row['is_active']) if is_active is None else bool(is_active)
            day = parse_day(row['next_run_date'])
            if active and not row['is_active'] and day < today:
                # дати, що минули на паузі, не списуємо
                day = next_after(day, row['frequency'], row['anchor_day'] or day.day, today - timedelta(days=1))
            conn.execute('UPDATE recurring_transactions SET is_active = %s, next_run_date = %s WHERE id = %s',
                         (active, day.isoformat(), recurring_id))
            if not active:
                conn.execute("UPDATE recurring_runs SET status = 'skipped' WHERE recurring_id = %s AND status = 'pending'",
                             (recurring_id,))
        return active

    # ── Списання (таймер) ─────────────────────────────────────────────────────

    def run_due(self, now: datetime | None = None) -> dict:
        """Списує все, чому настав час. Повертає лічильники за результатом."""
        self.ensure_schema()
        now = (now or datetime.now(KYIV)).astimezone(KYIV)
        stats = {'done': 0, 'retry': 0, 'failed': 0, 'skipped': 0}
        if now.hour < RUN_FROM_HOUR:
            return stats
        self._plan(now.date())
        ts = now.timestamp()
        with get_connection() as conn:
            runs = conn.execute(
                "SELECT id FROM recurring_runs WHERE (status = 'pending' AND next_try <= %s) "
                "OR (status = 'processing' AND claimed_at < %s) ORDER BY id", (ts, ts - STALE_SECONDS)).fetchall()
        for r in runs:
            try:
                result = self._execute(int(r['id']), now)
            except Exception:
                # один платіж не зупиняє решту; обірвана спроба повториться через STALE_SECONDS
                log.exception('recurring run %s crashed', r['id'])
                continue
            if result:
                stats[result] += 1
        return stats

    def _plan(self, today: date) -> None:
        with get_connection() as conn:
            due = conn.execute('SELECT * FROM recurring_transactions WHERE is_active = %s AND next_run_date <= %s',
                               (True, today.isoformat())).fetchall()
        for row in due:
            day = parse_day(row['next_run_date'])
            following = next_after(day, row['frequency'], row['anchor_day'] or day.day, today)
            with get_connection() as conn:
                moved = conn.execute(
                    'UPDATE recurring_transactions SET next_run_date = %s WHERE id = %s AND next_run_date = %s AND is_active = %s',
                    (following.isoformat(), row['id'], row['next_run_date'], True))
                if moved.rowcount:
                    conn.execute('INSERT INTO recurring_runs (recurring_id, due_date, run_day) VALUES (%s, %s, %s) '
                                 'ON CONFLICT (recurring_id, due_date) DO NOTHING',
                                 (row['id'], day.isoformat(), today.isoformat()))

    def _execute(self, run_id: int, now: datetime) -> str | None:
        ts = now.timestamp()
        with get_connection() as conn:
            run = conn.execute('SELECT * FROM recurring_runs WHERE id = %s', (run_id,)).fetchone()
            if not run:
                return None
            claimed = conn.execute(
                "UPDATE recurring_runs SET status = 'processing', attempts = attempts + 1, claimed_at = %s "
                "WHERE id = %s AND attempts = %s AND (status = 'pending' OR (status = 'processing' AND claimed_at < %s))",
                (ts, run_id, run['attempts'], ts - STALE_SECONDS))
            if not claimed.rowcount:
                return None      # спробу вже забрав інший процес
            rec = conn.execute('SELECT * FROM recurring_transactions WHERE id = %s', (run['recurring_id'],)).fetchone()

        attempt = int(run['attempts']) + 1
        user_id, title, amount = int(rec['user_id']), rec['title'], float(rec['amount'])
        money = f'{amount:,.2f}'.replace(',', ' ').replace('.', ',') + ' TAX'

        if self._already_paid(run_id, attempt):
            return self._finish(run_id, 'done')
        if not rec['is_active']:
            return self._finish(run_id, 'skipped')

        try:
            AccountService().transfer(
                user_id, rec['recipient_account'] or '', amount,
                rec['description'] or f'Регулярний платіж: {title}',
                idempotency_key=f'recurring-{run_id}-{attempt}', scheduled=True)
        except ValueError as exc:
            return self._not_paid(run, rec, attempt, now, money, str(exc))
        self._finish(run_id, 'done')
        self._notify(user_id, 'recurring_paid', 'Регулярний платіж виконано', f'{title} · {money}')
        return 'done'

    def _not_paid(self, run: dict, rec: dict, attempt: int, now: datetime, money: str, reason: str) -> str:
        user_id, title = int(rec['user_id']), rec['title']
        account = self._accounts.get_account_by_user_id(user_id)
        short = account is not None and float(account['balance']) < float(rec['amount'])
        retry_at = now + timedelta(seconds=RETRY_SECONDS)
        if short and retry_at.date().isoformat() == run['run_day']:
            with get_connection() as conn:
                conn.execute("UPDATE recurring_runs SET status = 'pending', next_try = %s, error = %s WHERE id = %s",
                             (retry_at.timestamp(), reason, run['id']))
            if attempt == 1:
                self._notify(user_id, 'recurring_retry', 'Бракує коштів на регулярний платіж',
                             f'{title} · {money} · {AGAIN_TODAY}')
            return 'retry'
        self._finish(int(run['id']), 'failed', reason)
        if not self._accounts.get_account_by_number(rec['recipient_account'] or ''):
            # платити нікому: далі не пробуємо, поки власник не створить новий платіж
            with get_connection() as conn:
                conn.execute('UPDATE recurring_transactions SET is_active = %s WHERE id = %s', (False, rec['id']))
        self._notify(user_id, 'recurring_failed', 'Регулярний платіж не виконано', f'{title} · {money} · {reason}')
        return 'failed'

    @staticmethod
    def _already_paid(run_id: int, attempt: int) -> bool:
        with get_connection() as conn:
            for n in range(1, attempt):
                if conn.execute("SELECT t.id FROM transactions t JOIN payment_orders p ON p.id = t.payment_order_id "
                                "WHERE p.idempotency_key = %s AND t.direction = 'out'", (f'recurring-{run_id}-{n}',)).fetchone():
                    return True
        return False

    @staticmethod
    def _finish(run_id: int, status: str, error: str = '') -> str:
        with get_connection() as conn:
            conn.execute('UPDATE recurring_runs SET status = %s, error = %s WHERE id = %s', (status, error, run_id))
        return status

    def _notify(self, user_id: int, kind: str, title: str, body: str) -> None:
        try:
            self._features.create_notification(user_id, kind, title, body, '🔁')
        except Exception:
            log.warning('recurring: notification was not saved')


recurring_service = RecurringService()
