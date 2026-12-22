"""Пристрої для пуш-сповіщень: застосунок реєструє свій APNs-токен після входу й прибирає перед виходом."""
from __future__ import annotations

from flask import Blueprint, g, jsonify, request

from ..services.push_service import push_service
from .helpers import api_error, auth_required, rate_limit

push_bp = Blueprint('push', __name__)


@push_bp.post('/devices')
@auth_required
def register_device():
    """POST /api/push/devices {token, env: production|sandbox, lang}. lang - мова, якою телефон чекає пуші."""
    try:
        data = request.get_json(force=True) or {}
        push_service.register(int(g.current_user['id']), str(data.get('token') or ''), str(data.get('env') or 'production'),
                              str(data.get('lang') or ''), g.current_token)
        return jsonify({'ok': True})
    except Exception as exc:
        return api_error(str(exc))


@push_bp.delete('/devices')
@auth_required
def unregister_device():
    """DELETE /api/push/devices {token} — цей пристрій більше не отримує сповіщень."""
    try:
        data = request.get_json(force=True, silent=True) or {}
        push_service.unregister(int(g.current_user['id']), str(data.get('token') or ''))
        return jsonify({'ok': True})
    except Exception as exc:
        return api_error(str(exc))


@push_bp.get('/settings')
@auth_required
def get_settings():
    """GET /api/push/settings - які події слати пушем і чи показувати в них суми."""
    try:
        return jsonify({'ok': True, 'data': push_service.prefs(int(g.current_user['id']))})
    except Exception as exc:
        return api_error(str(exc))


@push_bp.patch('/settings')
@auth_required
def change_settings():
    """PATCH /api/push/settings {groups: {income: false}, details: false} - лише те, що змінилося."""
    try:
        data = request.get_json(force=True)
        if not isinstance(data, dict):
            return api_error('Некоректні налаштування сповіщень.')
        return jsonify({'ok': True, 'data': push_service.set_prefs(int(g.current_user['id']), data)})
    except Exception as exc:
        return api_error(str(exc))


@push_bp.post('/test')
@auth_required
@rate_limit(5, 60, key_func=lambda: f"push:test:{g.current_user['id']}")
def send_test():
    """POST /api/push/test {token} - пробний пуш на цей телефон. sent: 0 - телефон ще не зареєстровано."""
    try:
        data = request.get_json(force=True, silent=True) or {}
        sent = push_service.test(int(g.current_user['id']), str(data.get('token') or '').strip())
        return jsonify({'ok': True, 'data': {'sent': sent}})
    except Exception as exc:
        return api_error(str(exc))
