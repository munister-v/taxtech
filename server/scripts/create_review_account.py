"""Демо-рахунок для рецензента App Store на живому банку.

Нові рахунки відкривають лише через Google або Apple (IDENTITY_POLICY), а рецензенту потрібен вхід
з паролем із App Store Connect. Пароль питаємо з клавіатури: його не видно ні на екрані, ні в історії команд.

Запуск з комп'ютера: scripts/create_review_account.sh root@<сервер> ~/.ssh/<ключ>
"""
from __future__ import annotations

import sys
from getpass import getpass
from pathlib import Path

if '__file__' in globals():
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
else:
    sys.path.insert(0, '.')

EMAIL, PHONE, NAME = 'demo@kopiyka.test', '+380000000001', 'App Review'


def main() -> int:
    from backend.database import get_connection
    from backend.services.auth_service import AuthService
    from backend.utils.security import hash_password, verify_password
    from backend.utils.validators import validate_password

    auth = AuthService()
    user = auth.users.get_by_phone_or_email(EMAIL)
    print(f'Рахунок {EMAIL} ' + ('вже є: зміниться лише пароль.' if user else 'ще не створено: зараз створимо.'))
    password = getpass('Пароль з App Store Connect (Sign-In Information): ')
    try:
        validate_password(password)
    except ValueError as exc:
        print(f'Нічого не змінено. {exc}')
        return 1
    if getpass('Ще раз: ') != password:
        print('Нічого не змінено: паролі не збігаються.')
        return 1
    if user:
        user_id = user['id']
        with get_connection() as conn:
            conn.execute('UPDATE users SET password_hash = %s WHERE id = %s', (hash_password(password), user_id))
    else:
        user_id = auth.users.create_user(full_name=NAME, phone=PHONE, email=EMAIL, password_hash=hash_password(password))
        auth.features.add_audit_log(user_id, 'register', 'Створено демо-рахунок для перевірки App Store.')
    account, new = auth.ensure_user_bank_account(user_id)
    if new:  # захист від шахрайства не дає новому рахунку платити одразу, а рецензент має спробувати все
        with get_connection() as conn:
            conn.execute("UPDATE users SET created_at = '2026-10-01 09:00:00' WHERE id = %s", (user_id,))
            conn.execute("UPDATE accounts SET created_at = '2026-10-01 09:00:00' WHERE user_id = %s", (user_id,))
    ok = verify_password(password, auth.users.get_by_phone_or_email(EMAIL)['password_hash'])
    print(f"Готово: {EMAIL}, рахунок {account['account_number']}, баланс {account['balance']} TAX, пароль "
          + ('працює.' if ok else 'НЕ ПРАЦЮЄ.'))
    return 0 if ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
