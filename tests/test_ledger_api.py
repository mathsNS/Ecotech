"""Testes de integração da API para ledger financeiro, chave Pix, liquidação e gestão Admin de saques (5.1)."""

import sqlite3
from datetime import datetime, timedelta

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'ledger_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-ledger-api-32-bytes-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-ledger-api-32-bytes-ok-123')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_api_saque_pix_ciclo_admin_pagar_e_estornar(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')

    # Apenas o repasse liquidado pode ser sacado.
    import ecotech.infrastructure.persistence.dados as dados_mod
    db = dados_mod.Dados()
    db.atualizar_pontos_cidadao('user-1', 5000)
    assert client.get('/api/v1/carteira', headers=h_cid).get_json()['saldo'] == 0
    db.registrar_credito_coleta_ledger('user-1', 'coleta-teste', 500, 2)
    db.liquidar_repasse_coleta('coleta-teste', 'empresa')

    carteira = client.get('/api/v1/carteira', headers=h_cid).get_json()
    assert carteira['saldo_disponivel'] >= 50.0
    assert 'saldo_pendente' in carteira
    assert 'ecopoints' in carteira

    # Solicita saque Pix com chave_pix
    saque_resp = client.post('/api/v1/saques', headers=h_cid, json={
        'valor': 20.0,
        'metodo': 'Pix',
        'titular': 'Maria Silva',
        'chave_pix': 'maria@pix.com.br',
        'id_cliente': 'saque-pix-51-1',
    })
    assert saque_resp.status_code == 201, saque_resp.get_json()
    saque_id = saque_resp.get_json()['saque']['id']

    # Admin lista saques pendentes
    lista = client.get('/api/v1/admin/saques?status=pendente', headers=h_adm)
    assert lista.status_code == 200
    encontrado = next(s for s in lista.get_json()['saques'] if s['id'] == saque_id)
    assert encontrado['chave_pix'] == 'maria@pix.com.br'

    # Admin paga sem protocolo -> 400; com protocolo -> 200
    sem_proto = client.post(
        f'/api/v1/admin/saques/{saque_id}/decisao',
        headers=h_adm,
        json={'acao': 'pagar', 'protocolo': ''},
    )
    assert sem_proto.status_code == 400

    pago = client.post(
        f'/api/v1/admin/saques/{saque_id}/decisao',
        headers=h_adm,
        json={'acao': 'pagar', 'protocolo': 'PIX-E2E-998877'},
    )
    assert pago.status_code == 200, pago.get_json()
    assert pago.get_json()['status'] == 'pago'

    # Segundo saque estornado libera o saldo de volta na carteira
    saldo_antes = client.get('/api/v1/carteira', headers=h_cid).get_json()['saldo']
    s2 = client.post('/api/v1/saques', headers=h_cid, json={
        'valor': 10.0,
        'metodo': 'Pix',
        'titular': 'Maria Silva',
        'chave_pix': 'invalida',
        'id_cliente': 'saque-pix-51-2',
    })
    assert s2.status_code == 201
    s2_id = s2.get_json()['saque']['id']
    est = client.post(
        f'/api/v1/admin/saques/{s2_id}/decisao',
        headers=h_adm,
        json={'acao': 'estornar', 'motivo': 'Chave Pix rejeitada pelo banco'},
    )
    assert est.status_code == 200
    saldo_depois = client.get('/api/v1/carteira', headers=h_cid).get_json()['saldo']
    assert saldo_depois == saldo_antes


def test_api_finalizacao_registra_ledger_pendente_e_liquidacao_libera(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    ponto_id = client.get('/api/v1/empresa/pontos', headers=h_emp).get_json()['pontos'][0]['id']
    amanha = datetime.now() + timedelta(days=2)
    if amanha.weekday() == 6:
        amanha += timedelta(days=1)

    criada = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'computador',
            'subcategoria': 'notebook_basico',
            'nome': 'Notebook Pro',
            'ano_fabricacao': '2023',
            'quantidade': '1',
            'peso_kg': '2.0',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert criada.status_code == 201, criada.get_json()
    sol_id = criada.get_json()['id']

    client.post(f'/api/v1/operacoes/{sol_id}/peso', headers=h_emp, json={'peso_kg': '2.1'})
    client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
    client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
    fin = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'funcionando'},
    )
    assert fin.status_code == 200, fin.get_json()

    cart1 = client.get('/api/v1/carteira', headers=h_cid).get_json()
    assert cart1['saldo_pendente'] > 0
    assert cart1['saldo'] == 0
    assert not any(e['solicitacao_id'] == sol_id for e in cart1['extrato_disponivel'])
    assert client.post('/api/v1/doacoes', headers=h_cid, json={
        'valor': 1, 'causa': 'reflorestamento',
    }).status_code == 400

    liq = client.post(f'/api/v1/operacoes/{sol_id}/liquidar-repasse', headers=h_emp)
    assert liq.status_code == 200, liq.get_json()
    cart2 = client.get('/api/v1/carteira', headers=h_cid).get_json()
    assert cart2['saldo_pendente'] == 0.0
    assert cart2['saldo'] == cart1['saldo_pendente']
