"""Пристрої для пуш-сповіщень: застосунок реєструє свій APNs-токен після входу й прибирає перед виходом."""
from __future__ import annotations

from flask import Blueprint, g, jsonify, request

from ..services.push_service import push_service
from .helpers import api_error, auth_required

push_bp = Blueprint('push', __name__)


@push_bp.post('/devices')
@auth_required
def register_device():
    """POST /api/push/devices {token, env: production|sandbox}."""
    try:
        data = request.get_json(force=True) or {}
        push_service.register(int(g.current_user['id']), str(data.get('token') or ''), str(data.get('env') or 'production'))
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
