"""Testes do Fluxo de Doação (carteira direta, parte do saque Pix, ledger, EcoPoints e Admin)."""

from __future__ import annotations

import sqlite3
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

from ecotech.infrastructure.persistence.dados import Dados
from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'doacoes.db')
    orig_connect = sqlite3.connect
    monkeypatch.setattr(
        'ecotech.infrastructure.persistence.dados.sqlite3.connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'segredo-jwt-doacoes-32-caracteres!!')
    app = criar_app()
    app.config['TESTING'] = True
    return app, db_path


def _login(client, tipo: str, credencial: str, senha: str) -> dict[str, str]:
    resp = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': credencial, 'senha': senha},
    )
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f"Bearer {resp.get_json()['access_token']}"}


def test_doacao_direta_debita_ledger_credita_ecopoints_e_aparece_no_admin(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    hdr_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    hdr_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')

    # Apenas cidadão acessa /api/v1/doacoes
    assert client.get('/api/v1/doacoes', headers=hdr_emp).status_code == 403

    db = Dados()
    db.registrar_credito_coleta_ledger('user-1', 'coleta-teste', 800, 2)
    db.liquidar_repasse_coleta('coleta-teste', 'empresa')

    r0 = client.get('/api/v1/doacoes', headers=hdr_cid)
    assert r0.status_code == 200
    painel0 = r0.get_json()
    assert len(painel0['causas']) == 4
    assert painel0['saldo_disponivel'] == 80.0

    ecopoints_antes = client.get('/api/v1/gamificacao', headers=hdr_cid).get_json()[
        'resumo'
    ]['saldo_ecopoints']

    # Valor abaixo de R$ 1,00 falha
    assert (
        client.post(
            '/api/v1/doacoes',
            headers=hdr_cid,
            json={'causa': 'inclusao_digital', 'valor': 0.50},
        ).status_code
        == 400
    )

    # Doação direta de R$ 10,00 (sem mínimo de R$ 25!)
    r_doa = client.post(
        '/api/v1/doacoes',
        headers=hdr_cid,
        json={
            'causa': 'inclusao_digital',
            'valor': 10.0,
            'id_cliente': 'doa-cli-1',
        },
    )
    assert r_doa.status_code == 201
    dados_doa = r_doa.get_json()
    doacao = dados_doa['doacao']
    assert doacao['protocolo'].startswith('DOA-')
    assert doacao['valor'] == 10.0
    assert doacao['ecopoints_bonus'] == 50  # 5 EcoPoints por R$ 1
    assert dados_doa['carteira']['saldo'] == 70.0
    assert dados_doa['carteira']['total_doado'] == 10.0

    # Idempotência por id_cliente não debita duas vezes
    r_dup = client.post(
        '/api/v1/doacoes',
        headers=hdr_cid,
        json={
            'causa': 'inclusao_digital',
            'valor': 10.0,
            'id_cliente': 'doa-cli-1',
        },
    )
    assert r_dup.status_code == 200
    assert r_dup.get_json()['repetido'] is True
    assert r_dup.get_json()['carteira']['saldo'] == 70.0

    # Bônus de EcoPoints foi creditado na gamificação!
    ecopoints_depois = client.get('/api/v1/gamificacao', headers=hdr_cid).get_json()[
        'resumo'
    ]['saldo_ecopoints']
    assert ecopoints_depois == ecopoints_antes + 50

    # Admin enxerga e marca como repassada
    assert client.get('/api/v1/admin/doacoes', headers=hdr_cid).status_code == 403
    r_adm = client.get('/api/v1/admin/doacoes', headers=hdr_adm)
    assert r_adm.status_code == 200
    adm_data = r_adm.get_json()
    assert adm_data['totais']['pendente_repasse'] == 10.0
    assert any(d['id'] == doacao['id'] for d in adm_data['doacoes'])

    r_rep = client.post(
        f"/api/v1/admin/doacoes/{doacao['id']}/repassar",
        headers=hdr_adm,
    )
    assert r_rep.status_code == 200
    assert r_rep.get_json()['doacao']['status'] == 'repassada'

    r_adm2 = client.get('/api/v1/admin/doacoes', headers=hdr_adm).get_json()
    assert r_adm2['totais']['pendente_repasse'] == 0.0
    assert r_adm2['totais']['ja_repassado'] == 10.0

    # A lista administrativa é limitada, mas os totais cobrem todos os repasses.
    for i in range(100):
        db.conn.execute("""
            INSERT INTO doacao_causa (id, usuario_id, causa_codigo, causa_titulo,
                                     valor_centavos, criado_em)
            VALUES (?, 'user-1', 'inclusao_digital', 'Escola', 100, '2026-09-01')
        """, (f'doa-{i}',))
    db.conn.commit()
    painel = db.listar_doacoes_admin()
    assert len(painel['doacoes']) == 100
    assert painel['totais']['quantidade'] == 101
    assert painel['totais']['total_geral'] == 110


def test_saque_pix_com_doacao_opcional_debita_ambos_e_gera_comprovante(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    db = Dados()
    db.registrar_credito_coleta_ledger('user-1', 'coleta-teste', 1000, 2)
    db.liquidar_repasse_coleta('coleta-teste', 'empresa')

    # Saque de R$ 45,00 + doação opcional de R$ 5,00 (10% de R$ 50,00)
    r = client.post(
        '/api/v1/saques',
        headers=hdr_cid,
        json={
            'valor': 45.0,
            'metodo': 'Pix',
            'titular': 'João Silva',
            'chave_pix': '123.456.789-09',
            'id_cliente': 'saque-doa-1',
            'doacao_valor': 5.0,
            'doacao_causa': 'reflorestamento',
        },
    )
    assert r.status_code == 201, r.get_json()
    body = r.get_json()
    assert body['saque']['valor'] == 45.0
    assert body['doacao']['valor'] == 5.0
    assert body['doacao']['origem'] == 'saque_pix'
    assert body['doacao']['saque_id'] == body['saque']['id']
    assert body['doacao']['ecopoints_bonus'] == 25
    # R$ 100,00 - R$ 45,00 (saque) - R$ 5,00 (doação) = R$ 50,00
    assert body['carteira']['saldo'] == 50.0
    assert body['carteira']['total_doado'] == 5.0

    # Não deixa sacar acima do saldo restante (R$ 50,00)
    r_exc = client.post(
        '/api/v1/saques',
        headers=hdr_cid,
        json={
            'valor': 55.0,
            'metodo': 'Pix',
            'titular': 'João Silva',
            'chave_pix': '123.456.789-09',
            'id_cliente': 'saque-doa-excedido',
        },
    )
    assert r_exc.status_code == 400


def test_saque_com_doacao_rollback_repeticao_e_concorrencia(tmp_path, monkeypatch):
    app, _ = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    headers = _login(client, 'cidadao', '12345678909', 'cidadao123')
    db = Dados()
    db.registrar_credito_coleta_ledger('user-1', 'coleta', 500, 2)
    db.liquidar_repasse_coleta('coleta', 'empresa')
    pedido = {
        'valor': 45, 'metodo': 'Pix', 'titular': 'João Silva',
        'chave_pix': 'joao@example.org', 'id_cliente': 'a' * 100,
        'doacao_valor': 5, 'doacao_causa': 'inclusao_digital',
    }
    for alteracao in (
        {'doacao_causa': 'inexistente'}, {'valor': 'NaN'}, {'valor': '0.001'},
        {'doacao_valor': 0.5}, {'doacao_valor': 'Infinity'}, {'valor': '1e100'},
    ):
        resp = client.post('/api/v1/saques', headers=headers, json=pedido | alteracao)
        assert resp.status_code == 400
    assert not db.buscar_saques_usuario('user-1')
    assert db.obter_resumo_ledger_cidadao('user-1')['saldo_disponivel'] == 50

    barreira = Barrier(2, timeout=10)

    def enviar(_):
        barreira.wait()
        return app.test_client().post('/api/v1/saques', headers=headers, json=pedido)

    with ThreadPoolExecutor(max_workers=2) as pool:
        respostas = list(pool.map(enviar, range(2)))
    assert sorted(r.status_code for r in respostas) == [200, 201]
    assert len({r.get_json()['doacao']['id'] for r in respostas}) == 1
    assert len(db.buscar_saques_usuario('user-1')) == 1
    assert db.buscar_total_doado_usuario('user-1') == 5
    assert db.buscar_resumo_movimentos_gamificacao('user-1')['ganhos'] == 25
    resumo = db.obter_resumo_ledger_cidadao('user-1')
    assert resumo['saldo_disponivel'] == 0
    assert resumo['saldo_reservado'] == 45
    for alteracao in ({'chave_pix': 'outro'}, {'doacao_valor': 0}, {'titular': 'Outra pessoa'}):
        resp = client.post('/api/v1/saques', headers=headers, json=pedido | alteracao)
        assert resp.status_code == 400
