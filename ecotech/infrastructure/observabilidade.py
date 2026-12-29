"""Observabilidade e crash reporting (Sentry Flask) com sanitizacao LGPD obrigatoria."""

from __future__ import annotations

import logging
import os
from typing import Any

logger = logging.getLogger(__name__)

CHAVES_SENSIVEIS = frozenset({
    'authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'asaas-access-token',
    'access_token',
    'refresh_token',
    'token',
    'senha',
    'senha_atual',
    'nova_senha',
    'nova_senha_confirmacao',
    'password',
    'password_hash',
    'secret',
    'cpf',
    'cnpj',
    'chave_pix',
    'pixaddresskey',
    'private_key',
})

_SENTRY_INICIALIZADO = False


def sanitizar_dados_lgpd(valor: Any) -> Any:
    """Remove recursivamente PII sensivel e credenciais de estruturas enviadas ao Sentry."""
    if isinstance(valor, dict):
        limpo = {}
        for k, v in valor.items():
            chave_norm = str(k).strip().lower()
            if chave_norm in CHAVES_SENSIVEIS or any(
                frag in chave_norm for frag in ('password', 'senha', 'secret', 'token', 'chave_pix')
            ):
                limpo[k] = '[REDACTED]'
            else:
                limpo[k] = sanitizar_dados_lgpd(v)
        return limpo
    if isinstance(valor, list):
        return [sanitizar_dados_lgpd(item) for item in valor]
    return valor


def sanitizar_evento_sentry(event: dict, _hint: dict | None = None) -> dict:
    """Hook before_send do Sentry para conformidade LGPD."""
    if not isinstance(event, dict):
        return event
    for secao in ('request', 'extra', 'contexts', 'user', 'breadcrumbs'):
        if secao in event and event[secao] is not None:
            event[secao] = sanitizar_dados_lgpd(event[secao])
    return event


def inicializar_observabilidade(ambiente: str | None = None) -> bool:
    """Inicializa Sentry no Flask somente quando ECOTECH_SENTRY_DSN estiver configurado."""
    global _SENTRY_INICIALIZADO
    dsn = os.environ.get('ECOTECH_SENTRY_DSN', '').strip()
    env = (ambiente or os.environ.get('ECOTECH_ENV', 'development')).strip().lower()
    if not dsn or env == 'testing':
        return False
    if _SENTRY_INICIALIZADO:
        return True
    try:
        import sentry_sdk
        from sentry_sdk.integrations.flask import FlaskIntegration
    except ImportError:  # pragma: no cover - degradacao defensiva
        logger.warning('ECOTECH_SENTRY_DSN definido, mas sentry-sdk nao esta instalado.')
        return False

    try:
        traces = float(os.environ.get('ECOTECH_SENTRY_TRACES_RATE', '0.05'))
    except ValueError:
        traces = 0.05

    opcoes: dict[str, Any] = {
        'dsn': dsn,
        'integrations': [FlaskIntegration()],
        'environment': env,
        'traces_sample_rate': max(0.0, min(1.0, traces)),
        'before_send': sanitizar_evento_sentry,
    }
    try:
        from sentry_sdk.consts import DEFAULT_OPTIONS
        if 'send_default_pii' in DEFAULT_OPTIONS:
            opcoes['send_default_pii'] = False
    except Exception:
        pass

    try:
        sentry_sdk.init(**opcoes)
    except Exception as exc:  # pragma: no cover - observabilidade nunca derruba a API
        logger.warning('Falha ao inicializar Sentry: %s', exc)
        return False
    _SENTRY_INICIALIZADO = True
    return True
