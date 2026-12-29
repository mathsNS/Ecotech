"""Testes de observabilidade Sentry e sanitizacao LGPD."""

from ecotech.infrastructure.observabilidade import (
    inicializar_observabilidade,
    sanitizar_evento_sentry,
)


def test_sanitizar_evento_sentry_remove_pii_e_credenciais_lgpd():
    evento = {
        'message': 'Erro simulado',
        'request': {
            'headers': {
                'Authorization': 'Bearer segredo.jwt',
                'Asaas-Access-Token': 'whsec_123',
                'User-Agent': 'EcoTech/1.0',
            },
            'data': {
                'cpf': '12345678909',
                'cnpj': '11222333000181',
                'chave_pix': 'joao@pix.com',
                'senha_atual': 'Segredo123!',
                'plano': 'professional',
            },
        },
        'extra': {'refresh_token': 'rt_999', 'operacao_id': 'op-1'},
    }

    limpo = sanitizar_evento_sentry(evento)
    assert limpo['request']['headers']['Authorization'] == '[REDACTED]'
    assert limpo['request']['headers']['Asaas-Access-Token'] == '[REDACTED]'
    assert limpo['request']['headers']['User-Agent'] == 'EcoTech/1.0'
    assert limpo['request']['data']['cpf'] == '[REDACTED]'
    assert limpo['request']['data']['cnpj'] == '[REDACTED]'
    assert limpo['request']['data']['chave_pix'] == '[REDACTED]'
    assert limpo['request']['data']['senha_atual'] == '[REDACTED]'
    assert limpo['request']['data']['plano'] == 'professional'
    assert limpo['extra']['refresh_token'] == '[REDACTED]'
    assert limpo['extra']['operacao_id'] == 'op-1'


def test_inicializar_observabilidade_e_noop_sem_dsn_ou_em_testing(monkeypatch):
    monkeypatch.delenv('ECOTECH_SENTRY_DSN', raising=False)
    assert inicializar_observabilidade('production') is False
    monkeypatch.setenv('ECOTECH_SENTRY_DSN', 'https://public@example.ingest.sentry.io/1')
    assert inicializar_observabilidade('testing') is False
