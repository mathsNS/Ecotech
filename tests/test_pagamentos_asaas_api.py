"""Testes completos do gateway Asaas: checkout B2B, transferencias Pix e webhooks idempotentes."""

from __future__ import annotations

import sqlite3

from ecotech.infrastructure.pagamentos import AsaasGateway, inferir_tipo_chave_pix_asaas
from ecotech.infrastructure.web import criar_app


def _criar_app_com_asaas(tmp_path, monkeypatch, http_client):
    db_path = str(tmp_path / 'asaas.db')
    monkeypatch.setenv('ECOTECH_DB_PATH', db_path)
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'segredo-jwt-asaas-testes-32-chars!!')
    app = criar_app()
    app.config['TESTING'] = True
    app.extensions['gateway_pagamento'] = AsaasGateway(
        api_key='asaas_sandbox_key_teste',
        ambiente='sandbox',
        webhook_token='whsec_ecotech_segredo',
        http_client=http_client,
    )
    return app, db_path


def _login(client, tipo, cred, senha):
    r = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': cred, 'senha': senha},
    )
    assert r.status_code == 200, r.get_json()
    return {'Authorization': f"Bearer {r.get_json()['access_token']}"}


def test_inferir_tipo_chave_pix_asaas():
    assert inferir_tipo_chave_pix_asaas('123.456.789-09') == ('12345678909', 'CPF')
    assert inferir_tipo_chave_pix_asaas('11.222.333/0001-81') == ('11222333000181', 'CNPJ')
    assert inferir_tipo_chave_pix_asaas('Ana@EcoTech.com') == ('ana@ecotech.com', 'EMAIL')
    assert inferir_tipo_chave_pix_asaas('(88) 99999-1234', 'telefone') == ('+5588999991234', 'PHONE')
    assert inferir_tipo_chave_pix_asaas('chave-evp-aleatoria-uuid') == ('chave-evp-aleatoria-uuid', 'EVP')


def test_checkout_assinatura_b2b_bloqueio_gratis_e_ativacao_via_webhook(tmp_path, monkeypatch):
    chamadas = []

    def fake_http(metodo, url, key, body):
        chamadas.append((metodo, url, body))
        if url.endswith('/customers'):
            return {'id': 'cus_sandbox_001'}
        if url.endswith('/subscriptions'):
            return {'id': 'sub_sandbox_001', 'status': 'ACTIVE'}
        if url.endswith('/subscriptions/sub_sandbox_001/payments'):
            return {'data': [{'id': 'pay_sandbox_001', 'invoiceUrl': 'https://sandbox.asaas.com/i/001'}]}
        if url.endswith('/payments/pay_sandbox_001/pixQrCode'):
            return {'payload': '00020126580014BR.GOV.BCB.PIX...', 'encodedImage': 'BASE64QR=='}
        if metodo == 'DELETE' and 'sub_sandbox_001' in url:
            return {'deleted': True}
        return {}

    app, _ = _criar_app_com_asaas(tmp_path, monkeypatch, fake_http)
    client = app.test_client()
    hdr_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    # 1. GET /planos indica gateway ativo (nao modo demonstracao)
    r_p = client.get('/api/v1/planos', headers=hdr_emp)
    assert r_p.status_code == 200
    pj = r_p.get_json()
    assert pj['gateway_ativo'] is True
    assert pj['gateway_ambiente'] == 'sandbox'
    assert pj['ambiente_demonstracao'] is False

    # 2. Troca gratuita direta para plano pago deve bloquear com 402
    r_bloq = client.post('/api/v1/planos/alterar', headers=hdr_emp, json={'plano': 'professional'})
    assert r_bloq.status_code == 402
    assert r_bloq.get_json()['requer_checkout'] is True

    # 3. Checkout cria cliente + assinatura + QR Pix na Asaas
    r_ck = client.post(
        '/api/v1/planos/checkout',
        headers=hdr_emp,
        json={'plano': 'professional', 'forma_pagamento': 'PIX'},
    )
    assert r_ck.status_code == 201, r_ck.get_json()
    ck = r_ck.get_json()['checkout']
    assert ck['psp_subscription_id'] == 'sub_sandbox_001'
    assert ck['pix_copia_cola'].startswith('000201')
    assert ck['invoice_url'] == 'https://sandbox.asaas.com/i/001'

    # 4. Webhook sem token valido -> 401
    r_wh_bad = client.post('/api/v1/webhooks/asaas', json={'event': 'PAYMENT_RECEIVED'})
    assert r_wh_bad.status_code == 401

    # 5. Webhook PAYMENT_RECEIVED ativa o plano e e idempotente na repeticao
    wh_payload = {
        'id': 'evt_pay_001',
        'event': 'PAYMENT_RECEIVED',
        'payment': {'id': 'pay_sandbox_001', 'subscription': 'sub_sandbox_001'},
    }
    r_wh1 = client.post(
        '/api/v1/webhooks/asaas',
        headers={'asaas-access-token': 'whsec_ecotech_segredo'},
        json=wh_payload,
    )
    assert r_wh1.status_code == 200
    assert r_wh1.get_json()['acao'] == 'plano_ativado:professional'

    r_wh2 = client.post(
        '/api/v1/webhooks/asaas',
        headers={'asaas-access-token': 'whsec_ecotech_segredo'},
        json=wh_payload,
    )
    assert r_wh2.status_code == 200
    assert r_wh2.get_json()['repetido'] is True

    r_p2 = client.get('/api/v1/planos', headers=hdr_emp).get_json()
    assert r_p2['plano_atual'] == 'professional'
    assert r_p2['assinatura_atual']['status'] == 'ativa'

    # 6. Downgrade para Free cancela assinatura na Asaas
    r_free = client.post('/api/v1/planos/alterar', headers=hdr_emp, json={'plano': 'free'})
    assert r_free.status_code == 200
    assert r_free.get_json()['plano_atual'] == 'free'
    assert any(m == 'DELETE' and 'sub_sandbox_001' in u for m, u, _ in chamadas)


def test_saque_pix_disparo_asaas_e_conciliacao_webhook_done_e_failed(tmp_path, monkeypatch):
    def fake_http(metodo, url, key, body):
        if url.endswith('/transfers'):
            if body['value'] == 30.0:
                return {'id': 'trf_pix_ok_001', 'status': 'PENDING'}
            return {'id': 'trf_pix_fail_002', 'status': 'PENDING'}
        return {}

    app, db_path = _criar_app_com_asaas(tmp_path, monkeypatch, fake_http)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    hdr_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')

    # Garante saldo disponivel de R$ 100,00 no ledger
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    cid_id = conn.execute("SELECT id_usuario FROM cidadao WHERE cpf = '12345678909'").fetchone()['id_usuario']
    conn.execute(
        """
        INSERT INTO lancamento_financeiro
            (id, usuario_id, solicitacao_id, saque_id, tipo, valor_centavos, status, descricao, criado_em)
        VALUES ('seed-asaas-1', ?, NULL, NULL, 'LIBERACAO_REPASSE', 10000, 'liquidado', 'Credito teste', '2026-12-29T09:00:00')
        """,
        (cid_id,),
    )
    conn.commit()
    conn.close()

    # Saque 1 (R$ 30) -> Admin dispara Pix Asaas -> Webhook TRANSFER_DONE liquida no ledger
    r_sq1 = client.post(
        '/api/v1/saques',
        headers=hdr_cid,
        json={'metodo': 'Pix', 'titular': 'João Silva', 'valor': 30.0, 'chave_pix': '12345678909'},
    )
    assert r_sq1.status_code == 201, r_sq1.get_json()
    sq1_id = r_sq1.get_json()['saque']['id']

    r_disp1 = client.post(f'/api/v1/admin/saques/{sq1_id}/disparar-pix', headers=hdr_adm)
    assert r_disp1.status_code == 200, r_disp1.get_json()
    assert r_disp1.get_json()['transferencia']['transfer_id'] == 'trf_pix_ok_001'

    # Impede duplo disparo no mesmo saque
    r_dup = client.post(f'/api/v1/admin/saques/{sq1_id}/disparar-pix', headers=hdr_adm)
    assert r_dup.status_code == 409

    r_wh_done = client.post(
        '/api/v1/webhooks/asaas',
        headers={'asaas-access-token': 'whsec_ecotech_segredo'},
        json={
            'id': 'evt_trf_001',
            'event': 'TRANSFER_DONE',
            'transfer': {'id': 'trf_pix_ok_001', 'endToEndIdentifier': 'E12345678202612291000'},
        },
    )
    assert r_wh_done.status_code == 200
    assert r_wh_done.get_json()['acao'] == f'saque_pago:{sq1_id}'

    # Saque 2 (R$ 25) -> Admin dispara Pix Asaas -> Webhook TRANSFER_FAILED estorna saldo automaticamente!
    saldo_pre_sq2 = float(client.get('/api/v1/carteira', headers=hdr_cid).get_json()['saldo'])
    r_sq2 = client.post(
        '/api/v1/saques',
        headers=hdr_cid,
        json={'metodo': 'Pix', 'titular': 'João Silva', 'valor': 25.0, 'chave_pix': '12345678909'},
    )
    assert r_sq2.status_code == 201
    sq2_id = r_sq2.get_json()['saque']['id']
    assert client.post(f'/api/v1/admin/saques/{sq2_id}/disparar-pix', headers=hdr_adm).status_code == 200

    r_wh_fail = client.post(
        '/api/v1/webhooks/asaas',
        headers={'asaas-access-token': 'whsec_ecotech_segredo'},
        json={
            'id': 'evt_trf_002',
            'event': 'TRANSFER_FAILED',
            'transfer': {'id': 'trf_pix_fail_002', 'failReason': 'Chave Pix invalida no destino'},
        },
    )
    assert r_wh_fail.status_code == 200
    assert r_wh_fail.get_json()['acao'] == f'saque_estornado:{sq2_id}'
    saldo_pos_estorno = float(client.get('/api/v1/carteira', headers=hdr_cid).get_json()['saldo'])
    assert abs(saldo_pos_estorno - saldo_pre_sq2) < 0.01
