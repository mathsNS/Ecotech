"""Testes de integração da API para cadastro operacional, MTR formal/SINIR, multiplos_pontos e relatórios por conclusão."""

import sqlite3
from datetime import date, datetime, timedelta

from ecotech.application.geolocalizacao import GeolocalizadorPorCep
from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'mtr_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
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
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-mtr-api-32-bytes-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-mtr-api-32-bytes-ok-123')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_api_cadastro_operacional_mtr_rascunho_pronto_e_sinir(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    db = dados_mod.Dados()
    db.atualizar_plano_empresa('user-2', 'professional')

    # Cadastro inicial incompleto -> rascunho
    cad_inicial = client.get('/api/v1/empresa/cadastro-operacional', headers=h_emp)
    assert cad_inicial.status_code == 200
    assert cad_inicial.get_json()['pronto'] is False
    assert cad_inicial.get_json()['status'] == 'rascunho'

    # Cria e finaliza solicitacao no ponto da empresa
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
            'nome': 'Notebook Corp',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '2.5',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert criada.status_code == 201, criada.get_json()
    sol_id = criada.get_json()['id']

    # Antes de finalizar, MTR bloqueado (400)
    pre_mtr = client.get(f'/api/v1/operacoes/{sol_id}/mtr', headers=h_emp)
    assert pre_mtr.status_code == 400

    # Avanca ate finalizar
    client.post(f'/api/v1/operacoes/{sol_id}/peso', headers=h_emp, json={'peso_kg': '2.5'})
    client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
    client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
    fin = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'funcionando'},
    )
    assert fin.status_code == 200, fin.get_json()
    op = fin.get_json()['operacao']
    assert op['mtr_disponivel'] is True
    assert op['mtr_pronto'] is False
    assert op['concluida_em'] is not None

    # MTR gerado como rascunho
    mtr_rascunho = client.get(f'/api/v1/operacoes/{sol_id}/mtr', headers=h_emp)
    assert mtr_rascunho.status_code == 200
    assert mtr_rascunho.headers.get('X-MTR-Status') == 'rascunho'
    assert mtr_rascunho.data.startswith(b'%PDF')

    # Completa cadastro operacional -> pronto
    futuro = (date.today() + timedelta(days=300)).isoformat()
    upd = client.put('/api/v1/empresa/cadastro-operacional', headers=h_emp, json={
        'responsavel_tecnico': 'Eng. Pedro',
        'cargo_responsavel': 'RT Ambiental',
        'telefone_operacional': '(88) 99999-1111',
        'licenca_ambiental_numero': 'LO-CE-2026-01',
        'licenca_ambiental_validade': futuro,
        'frota': [{'placa': 'EC02A26', 'modelo': 'Sprinter'}],
        'motoristas': [{'nome': 'Marcos Motorista', 'cpf': '12345678900'}],
        'destinador_nome': 'Recicla Kariri Destinacao',
        'destinador_cnpj': '11222333000181',
        'destinador_licenca': 'LO-DEST-01',
    })
    assert upd.status_code == 200, upd.get_json()
    assert upd.get_json()['pronto'] is True

    mtr_pronto = client.get(f'/api/v1/operacoes/{sol_id}/mtr', headers=h_emp)
    assert mtr_pronto.status_code == 200
    assert mtr_pronto.headers.get('X-MTR-Status') == 'pronto'

    # Registra protocolo SINIR -> emitido_sinir
    sinir = client.post(
        f'/api/v1/operacoes/{sol_id}/mtr/sinir',
        headers=h_emp,
        json={'protocolo_sinir': 'SINIR-2026-4455'},
    )
    assert sinir.status_code == 200, sinir.get_json()
    assert sinir.get_json()['mtr_status'] == 'emitido_sinir'

    mtr_sinir = client.get(f'/api/v1/operacoes/{sol_id}/mtr', headers=h_emp)
    assert mtr_sinir.headers.get('X-MTR-Status') == 'emitido_sinir'


def test_api_enforce_multiplos_pontos_por_plano_e_relatorio_por_conclusao(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    db = dados_mod.Dados()
    db.atualizar_plano_empresa('user-2', 'free')

    novo_ponto = {
        'nome': 'Filial 2',
        'cep': '63010010',
        'logradouro': 'Rua Nova',
        'numero': '200',
        'bairro': 'Centro',
        'cidade': 'Juazeiro do Norte',
        'uf': 'CE',
        'capacidade_kg': 300,
    }
    # Free com 1 ponto ativo -> bloqueado (403)
    bloq = client.post('/api/v1/empresa/pontos', headers=h_emp, json=novo_ponto)
    assert bloq.status_code == 403, bloq.get_json()
    assert bloq.get_json()['upgrade'] is True

    # Enterprise -> permitido (201)
    db.atualizar_plano_empresa('user-2', 'enterprise')
    ok = client.post('/api/v1/empresa/pontos', headers=h_emp, json=novo_ponto)
    assert ok.status_code == 201, ok.get_json()

    # Relatorio filtra por concluida_em quando presente
    hoje_str = date.today().isoformat()
    rel = client.get(f'/api/v1/relatorios?data_inicio={hoje_str}&data_fim={hoje_str}', headers=h_emp)
    assert rel.status_code == 200
    assert 'destinacao_adequada_pct' in rel.get_json()['pnrs']
