"""Репозиторій прив'язаних облікових записів Google і Apple."""
from __future__ import annotations

from ..database import get_returning_id_suffix, insert_last_id
from .base import BaseRepository

_INSERT = 'INSERT INTO user_identities (user_id, provider, subject, email) VALUES (%s, %s, %s, %s)'


class IdentityRepository(BaseRepository):
    def find_user(self, provider: str, subject: str):
        """Користувач, до якого прив'язано цю людину з Google чи Apple."""
        with self.connection() as conn:
            return conn.execute(
                'SELECT u.* FROM user_identities i JOIN users u ON u.id = i.user_id'
                ' WHERE i.provider = %s AND i.subject = %s',
                (provider, subject),
            ).fetchone()

    def list_for_user(self, user_id: int):
        with self.connection() as conn:
            return conn.execute(
                'SELECT provider, email, created_at FROM user_identities WHERE user_id = %s ORDER BY id',
                (user_id,),
            ).fetchall()

    def add(self, user_id: int, provider: str, subject: str, email: str) -> None:
        with self.connection() as conn:
            conn.execute(_INSERT, (user_id, provider, subject, email))

    def remove(self, user_id: int, provider: str) -> bool:
        with self.connection() as conn:
            result = conn.execute('DELETE FROM user_identities WHERE user_id = %s AND provider = %s', (user_id, provider))
            return (result.rowcount or 0) > 0

    def create_user(self, *, full_name: str, phone: str, email: str, password_hash: str,
                    provider: str, subject: str, identity_email: str) -> int:
        """Новий користувач разом із прив'язкою, однією транзакцією: без прив'язки в нього не було б жодного входу."""
        with self.connection() as conn:
            cursor = conn.execute(
                "INSERT INTO users(full_name, phone, email, password_hash, role) VALUES(%s, %s, %s, %s, 'user')"
                + get_returning_id_suffix(),
                (full_name, phone, email, password_hash),
            )
            user_id = insert_last_id(cursor)
            conn.execute(_INSERT, (user_id, provider, subject, identity_email))
            return user_id
