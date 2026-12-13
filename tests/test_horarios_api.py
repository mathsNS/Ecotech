"""Testes de contrato da API para horários de pontos, bases e validação na solicitação (4.2)."""

import sqlite3
from datetime import datetime, timedelta

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'horarios_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-horarios-32-bytes-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-horarios-32-bytes-ok-123')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def _proxima_data_dia_semana(dia_semana: int) -> datetime:
    base = datetime.now() + timedelta(days=2)
    while base.weekday() != dia_semana:
        base += timedelta(days=1)
    return base


def test_api_empresa_configura_horario_e_categorias_do_ponto_e_solicitacao_respeita(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    pontos = client.get('/api/v1/empresa/pontos', headers=h_emp).get_json()['pontos']
    ponto_id = pontos[0]['id']

    # Configura ponto para abrir apenas terça 10:00–16:00 e aceitar apenas 'celular'
    patch = client.patch(
        f'/api/v1/empresa/pontos/{ponto_id}',
        headers=h_emp,
        json={
            'horario_funcionamento': [
                {'dia_semana': 1, 'inicio': '10:00', 'fim': '16:00'},
            ],
            'categorias_aceitas': ['celular'],
        },
    )
    assert patch.status_code == 200, patch.get_json()
    ponto_atualizado = patch.get_json()
    assert ponto_atualizado['categorias_aceitas'] == ['celular']
    assert len(ponto_atualizado['horario_funcionamento']) == 1

    # Cidadão vê horário e categorias no GET /pontos-coleta
    lista_cid = client.get('/api/v1/pontos-coleta', headers=h_cid).get_json()['pontos']
    alvo = next(p for p in lista_cid if p['id'] == ponto_id)
    assert alvo['categorias_aceitas'] == ['celular']
    assert '10:00–16:00' in alvo['horario_resumo']

    # Tentar entregar computador nesse ponto -> 400 (categoria nao aceita)
    terca = _proxima_data_dia_semana(1)
    resp_cat = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'computador',
            'subcategoria': 'notebook_basico',
            'nome': 'Notebook',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '2.0',
            'data_coleta': terca.strftime('%Y-%m-%d'),
            'horario_inicio': '11:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert resp_cat.status_code == 400
    assert 'categoria' in resp_cat.get_json()['erro'].lower()

    # Tentar entregar celular na quarta (ponto fechado) -> 400
    quarta = _proxima_data_dia_semana(2)
    resp_dia = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'celular',
            'subcategoria': 'smartphone_medio',
            'nome': 'Celular',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '0.3',
            'data_coleta': quarta.strftime('%Y-%m-%d'),
            'horario_inicio': '11:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert resp_dia.status_code == 400
    assert 'não funciona' in resp_dia.get_json()['erro'].lower()

    # Tentar entregar celular na terça 11:00-12:00 -> 201
    resp_ok = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'celular',
            'subcategoria': 'smartphone_medio',
            'nome': 'Celular OK',
            'ano_fabricacao': '2023',
            'quantidade': '1',
            'peso_kg': '0.3',
            'data_coleta': terca.strftime('%Y-%m-%d'),
            'horario_inicio': '11:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert resp_ok.status_code == 201, resp_ok.get_json()


def test_api_base_operacional_expoe_e_atualiza_categorias_janelas_e_indisponibilidade(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    bases = client.get('/api/v1/empresa/bases', headers=h_emp).get_json()['bases']
    assert len(bases) >= 1
    base_id = bases[0]['id']

    ate = (datetime.now() + timedelta(days=3)).replace(microsecond=0).isoformat()
    patch = client.patch(
        f'/api/v1/empresa/bases/{base_id}',
        headers=h_emp,
        json={
            'categorias_atendidas': ['celular', 'computador'],
            'disponibilidade': [
                {'dia_semana': 0, 'inicio': '08:00', 'fim': '17:00'},
                {'dia_semana': 5, 'inicio': '08:00', 'fim': '12:00'},
            ],
            'indisponivel_ate': ate,
        },
    )
    assert patch.status_code == 200, patch.get_json()
    body = patch.get_json()
    assert body['categorias_atendidas'] == ['celular', 'computador']
    assert len(body['disponibilidade']) == 2
    assert body['indisponivel_ate'] == ate
