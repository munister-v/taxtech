"""Списує регулярні платежі, яким настав час. Запускає таймер kopiyka-recurring.timer кожні 5 хвилин.

    python scripts/run_recurring.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from backend.services.push_service import push_service  # noqa: E402
from backend.services.recurring_service import recurring_service  # noqa: E402

if __name__ == '__main__':
    stats = recurring_service.run_due()
    push_service.flush()
    if any(stats.values()):
        print('recurring:', ', '.join(f'{k} {v}' for k, v in stats.items() if v))
