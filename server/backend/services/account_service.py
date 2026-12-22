"""Сервіс рахунків і транзакцій."""
from __future__ import annotations

import logging
from datetime import date

from ..repositories.account_repository import AccountRepository
from ..repositories.feature_repository import FeatureRepository
from ..repositories.user_repository import UserRepository
from ..utils.validators import validate_positive_amount

log = logging.getLogger(__name__)


class AccountService:
    def __init__(self) -> None:
        self.accounts = AccountRepository()
        self.users = UserRepository()
        self.features = FeatureRepository()

    def get_main_account(self, user_id: int) -> dict:
        account = self.accounts.get_account_by_user_id(user_id)
        if not account:
            raise ValueError('Рахунок користувача не знайдено.')
        return account

    def topup(self, user_id: int, amount: float, description: str = 'Поповнення рахунку') -> dict:
        validate_positive_amount(amount)
        account = self.get_main_account(user_id)
        new_balance = round(account['balance'] + amount, 2)
        self.accounts.update_balance(account['id'], new_balance)
        self.accounts.add_transaction(account['id'], 'topup', 'in', amount, description)
        self.features.add_audit_log(user_id, 'topup', f'Поповнення на {amount:.2f} TAX.')
        return self.get_main_account(user_id)

    def transfer(self, user_id: int, recipient_account_number: str, amount: float, description: str, idempotency_key: str | None = None, scheduled: bool = False) -> dict:
        from ..services.payment_core import PaymentCore
        validate_positive_amount(amount)
        core = PaymentCore()
        result = core.transfer(
            user_id=user_id,
            recipient_account_number=recipient_account_number,
            amount=amount,
            description=description,
            idempotency_key=idempotency_key,
            scheduled=scheduled,
        )
        # Check budget limit for sender
        try:
            self._check_budget_alert(user_id, result['account']['id'], 'transfer')
        except Exception:
            log.warning('budget limit was not checked', exc_info=True)
        return result['account']

    def _check_budget_alert(self, user_id: int, account_id: int, tx_type: str) -> None:
        """Fire a notification if a budget limit is exceeded this month."""
        limits = self.features.list_budget_limits(user_id)
        limit_map = {l['tx_type']: float(l['monthly_limit']) for l in limits}
        if tx_type not in limit_map:
            return
        monthly_limit = limit_map[tx_type]
        analytics = self.accounts.get_analytics(account_id)
        spent = sum(float(r['total']) for r in analytics['by_type'] if r['tx_type'] == tx_type and r['direction'] == 'out')
        pct = int(spent / monthly_limit * 100) if monthly_limit > 0 else 0
        label = {'transfer': 'Перекази'}.get(tx_type, tx_type)
        limit_text = f'{monthly_limit:,.0f}'.replace(',', ' ')
        if pct >= 100:
            kind, icon = 'budget_exceeded', '🚨'
            title = f'Бюджет перевищено ({label})'
            spent_text = f'{spent:,.0f}'.replace(',', ' ')
            body = f'Витрачено {spent_text} TAX з {limit_text} TAX ліміту цього місяця'
        elif pct >= 80:
            kind, icon = 'budget_warning', '⚠️'
            title = f'Бюджет майже вичерпано ({label})'
            body = f'Витрачено {pct}% від {limit_text} TAX ліміту'
        else:
            return
        # раз на місяць для кожного ліміту, а не після кожного переказу; новий ліміт - нове попередження
        if not self.features.noticed_since(user_id, kind, title, f' {limit_text} TAX ліміту', date.today().replace(day=1)):
            self.features.create_notification(user_id, kind, title, body, icon)

    def list_transactions(self, user_id: int, from_date: str | None = None, to_date: str | None = None, tx_type: str | None = None, direction: str | None = None, search: str | None = None, min_amount: float | None = None, max_amount: float | None = None) -> list[dict]:
        account = self.get_main_account(user_id)
        return self.accounts.list_transactions(account['id'], from_date=from_date, to_date=to_date, tx_type=tx_type, direction=direction, search=search, min_amount=min_amount, max_amount=max_amount)

    def get_transaction(self, user_id: int, transaction_id: int) -> dict:
        account = self.get_main_account(user_id)
        tx = self.accounts.get_transaction(transaction_id, account['id'])
        if not tx:
            raise ValueError('Транзакцію не знайдено.')
        return tx

    def get_analytics(self, user_id: int) -> dict:
        account = self.get_main_account(user_id)
        return self.accounts.get_analytics(account['id'])

    def get_balance_history(self, user_id: int, days: int = 14) -> list:
        account = self.get_main_account(user_id)
        return self.accounts.get_balance_history(account['id'], days=days)

    def export_csv(self, user_id: int, from_date: str | None = None, to_date: str | None = None) -> str:
        account = self.get_main_account(user_id)
        return self.accounts.export_transactions_csv(account['id'], from_date=from_date, to_date=to_date)

    def get_spending_insights(self, user_id: int) -> dict:
        account = self.get_main_account(user_id)
        return self.accounts.get_spending_insights(account['id'])

    def update_transaction_note(self, user_id: int, transaction_id: int, note: str) -> dict:
        account = self.get_main_account(user_id)
        ok = self.accounts.update_transaction_note(transaction_id, account['id'], note)
        if not ok:
            raise ValueError('Транзакцію не знайдено.')
        return self.accounts.get_transaction(transaction_id, account['id'])

    def list_transactions_with_contact(self, user_id: int, contact_account: str) -> list:
        account = self.get_main_account(user_id)
        return self.accounts.list_transactions_with_contact(account['id'], contact_account)

    def get_achievements(self, user_id: int) -> dict:
        account = self.get_main_account(user_id)
        data = self.accounts.get_achievements_data(account['id'], user_id)

        all_achievements = [
            {'id': 'first_tx',     'title': 'Перша операція',       'desc': 'Виконайте першу транзакцію',      'icon': '🎯', 'done': data['tx_count'] >= 1},
            {'id': 'tx_10',        'title': '10 операцій',          'desc': 'Виконайте 10 транзакцій',          'icon': '📊', 'done': data['tx_count'] >= 10},
            {'id': 'tx_50',        'title': '50 операцій',          'desc': 'Виконайте 50 транзакцій',          'icon': '💫', 'done': data['tx_count'] >= 50},
            {'id': 'first_donate', 'title': 'Перший донат',         'desc': 'Задонатьте будь-яку суму',         'icon': '❤️', 'done': data['total_donated'] > 0},
            {'id': 'donate_1k',    'title': 'Донат 1 000 TAX',        'desc': 'Задонатьте загалом 1 000 TAX',        'icon': '💙', 'done': data['total_donated'] >= 1000},
            {'id': 'donate_10k',   'title': 'Меценат',              'desc': 'Задонатьте загалом 10 000 TAX',       'icon': '🏅', 'done': data['total_donated'] >= 10000},
            {'id': 'first_goal',   'title': 'Перша ціль',           'desc': 'Досягніть першої цілі',            'icon': '🎉', 'done': data['goals_done'] >= 1},
            {'id': 'goals_3',      'title': 'Три цілі',             'desc': 'Досягніть 3 цілі накопичень',      'icon': '🏆', 'done': data['goals_done'] >= 3},
            {'id': 'saver_1k',     'title': 'Накопичувач',          'desc': 'Накопичте загалом 1 000 TAX',         'icon': '💰', 'done': data['total_saved'] >= 1000},
            {'id': 'saver_10k',    'title': 'Великий заощаджувач',  'desc': 'Накопичте загалом 10 000 TAX',        'icon': '🏦', 'done': data['total_saved'] >= 10000},
            {'id': 'family',       'title': 'Близькі поруч',         'desc': 'Додайте 3 контакти',               'icon': '👥', 'done': data['contacts_count'] >= 3},
            {'id': 'transfer_5',   'title': 'Активний',              'desc': 'Виконайте 5 переказів',            'icon': '💸', 'done': data['transfers_count'] >= 5},
        ]
        done_count = sum(1 for a in all_achievements if a['done'])
        return {'achievements': all_achievements, 'done': done_count, 'total': len(all_achievements)}
