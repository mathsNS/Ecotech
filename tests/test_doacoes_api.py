"""Testes do Fluxo de Doação (carteira direta, parte do saque Pix, ledger, EcoPoints e Admin)."""

from __future__ import annotations

import sqlite3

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

    # Garante saldo conhecido de R$ 80,00 (8000 pontos)
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    cid_id = conn.execute(
        "SELECT id_usuario FROM cidadao WHERE cpf = '12345678909'"
    ).fetchone()['id_usuario']
    conn.execute('DELETE FROM saque WHERE id_usuario = ?', (cid_id,))
    conn.execute('UPDATE cidadao SET pontos = 8000 WHERE id_usuario = ?', (cid_id,))
    conn.commit()
    conn.close()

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


def test_saque_pix_com_doacao_opcional_debita_ambos_e_gera_comprovante(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    cid_id = conn.execute(
        "SELECT id_usuario FROM cidadao WHERE cpf = '12345678909'"
    ).fetchone()['id_usuario']
    conn.execute('DELETE FROM saque WHERE id_usuario = ?', (cid_id,))
    conn.execute('UPDATE cidadao SET pontos = 10000 WHERE id_usuario = ?', (cid_id,))
    conn.commit()
    conn.close()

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
