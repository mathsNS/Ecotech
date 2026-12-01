"""Testes de integração da API para pisos por classe, taxa fixa anticonluio e alertas de subfaturamento (5.2)."""

import sqlite3

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'anticonluio_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-anticonluio-32-bytes')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-anticonluio-32-bytes-ok')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_api_admin_gerencia_pisos_classe_e_consulta_alertas_subfaturamento(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    # Cidadao nao acessa rotas admin
    assert client.get('/api/v1/admin/pisos-classe', headers=h_cid).status_code == 403

    lista = client.get('/api/v1/admin/pisos-classe', headers=h_adm)
    assert lista.status_code == 200
    classes = lista.get_json()['classes']
    assert len(classes) == 5

    upd = client.patch(
        '/api/v1/admin/pisos-classe/telefonia',
        headers=h_adm,
        json={'piso_reais_por_kg': 30.0, 'taxa_fixa_reais': 9.5},
    )
    assert upd.status_code == 200, upd.get_json()
    assert upd.get_json()['piso_reais_por_kg'] == 30.0
    assert upd.get_json()['taxa_fixa_reais'] == 9.5

    alertas = client.get('/api/v1/admin/subfaturamento', headers=h_adm)
    assert alertas.status_code == 200
    assert alertas.get_json()['total'] == 0


def test_api_oportunidade_expoe_piso_taxa_e_valida_proposta_pre_contato(tmp_path, monkeypatch):
    from datetime import datetime, timedelta
    import ecotech.infrastructure.persistence.dados as dados_mod
    from ecotech.application.geolocalizacao import GeolocalizadorPorCep

    monkeypatch.setattr(
        GeolocalizadorPorCep,
        'consultar_cep',
        lambda self, cep: {
            'cep': '63010010',
            'logradouro': 'Av Padre Cicero',
            'bairro': 'Centro',
            'cidade': 'Juazeiro do Norte',
            'uf': 'CE',
            'latitude': -7.2131,
            'longitude': -39.3151,
        },
    )

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    amanha = datetime.now() + timedelta(days=2)
    if amanha.weekday() == 6:
        amanha += timedelta(days=1)

    criada = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'domiciliar',
            'tipo_dispositivo': 'celular',
            'nome': 'Lote celulares',
            'ano_fabricacao': '2023',
            'quantidade': '1',
            'peso_kg': '3.5',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
            'cep': '01310-100',
            'logradouro': 'Av Paulista',
            'numero': '1000',
            'bairro': 'Bela Vista',
            'cidade': 'Sao Paulo',
            'uf': 'SP',
        },
        content_type='multipart/form-data',
    )
    assert criada.status_code == 201, criada.get_json()
    sol_id = criada.get_json()['id']

    db = dados_mod.Dados()
    row_of = db.conn.execute(
        "SELECT empresa_id FROM oferta_coleta WHERE solicitacao_id=? AND status='ATIVA' LIMIT 1",
        (sol_id,),
    ).fetchone()
    assert row_of is not None, 'Despacho automatico deveria gerar oferta ativa'
    cred_map = {
        'user-2': ('11222333000181', 'empresa123'),
        'user-7': ('14380200000121', 'techlixo123'),
    }
    cnpj, senha = cred_map.get(row_of['empresa_id'], ('11222333000181', 'empresa123'))
    h_emp = _login(client, 'empresa', cnpj, senha)

    op_resp = client.get('/api/v1/empresa/oportunidades', headers=h_emp)
    assert op_resp.status_code == 200
    oportunidades = op_resp.get_json()['oportunidades']
    oferta = next(o for o in oportunidades if o['solicitacao_id'] == sol_id)

    assert oferta['classe_preco'] == 'telefonia'
    assert oferta['piso_minimo_reais'] >= 87.5  # 3.5 kg * R$ 25/kg
    assert oferta['taxa_fixa_reais'] > 0

    # Proposta abaixo do piso -> 400
    abaixo = client.post(
        f'/api/v1/empresa/oportunidades/{oferta["id"]}/aceitar',
        headers=h_emp,
        json={'valor_proposto': 50.0},
    )
    assert abaixo.status_code == 400, abaixo.get_json()

    # Proposta valida -> 200 e registra valor na operacao
    valida = client.post(
        f'/api/v1/empresa/oportunidades/{oferta["id"]}/aceitar',
        headers=h_emp,
        json={'valor_proposto': 110.0},
    )
    assert valida.status_code == 200, valida.get_json()
    assert valida.get_json()['proposta']['valor_proposto_reais'] == 110.0

    detalhe = client.get(f'/api/v1/solicitacoes/{sol_id}', headers=h_cid).get_json()
    assert detalhe['valor_proposta_aceita_reais'] == 110.0
    assert detalhe['taxa_fixa_snapshot_reais'] > 0
