"""Testes de integracao da tela/API de pontos proximos: mapa, aberto/fechado, raio e destaque por plano."""

from datetime import datetime

from ecotech.application.agendamento import avaliar_status_funcionamento
from ecotech.infrastructure.persistence.dados import Dados
from ecotech.infrastructure.web import criar_app


def _login(client, tipo, credencial, senha):
    resp = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': credencial, 'senha': senha},
    )
    assert resp.status_code == 200, resp.get_json()
    token = resp.get_json()['access_token']
    return {'Authorization': f'Bearer {token}'}


def test_avaliar_status_funcionamento_aberto_e_fechado():
    horarios = [
        {'dia_semana': 0, 'inicio': '08:00', 'fim': '18:00'},
        {'dia_semana': 1, 'inicio': '09:00', 'fim': '17:00'},
    ]
    # Segunda 10:30 -> aberto
    res_aberto = avaliar_status_funcionamento(
        horarios, agora=datetime(2026, 12, 28, 10, 30)
    )
    assert res_aberto['aberto_agora'] is True
    assert res_aberto['status_funcionamento'] == 'aberto'
    assert '18:00' in res_aberto['status_texto']

    # Segunda 20:00 -> fechado, abre amanha as 09:00
    res_fechado = avaliar_status_funcionamento(
        horarios, agora=datetime(2026, 12, 28, 20, 0)
    )
    assert res_fechado['aberto_agora'] is False
    assert res_fechado['status_funcionamento'] == 'fechado'
    assert 'amanhã às 09:00' in res_fechado['status_texto']

    # Domingo 11:00 -> fechado, abre amanha (segunda) as 08:00
    res_dom = avaliar_status_funcionamento(
        horarios, agora=datetime(2026, 12, 27, 11, 0)
    )
    assert res_dom['aberto_agora'] is False
    assert '08:00' in res_dom['status_texto']


def test_api_pontos_coleta_retorna_coordenadas_distancia_raio_e_destaque_por_plano(
    tmp_path, monkeypatch
):
    db_path = tmp_path / 'ecotech_mapa.db'
    monkeypatch.setenv('ECOTECH_DB_PATH', str(db_path))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    app = criar_app()
    client = app.test_client()

    # Define planos distintos para validar hierarquia Enterprise (2) > Professional (1) > Free (0)
    dados = Dados(str(db_path))
    try:
        dados.atualizar_plano_empresa('user-2', 'enterprise')
        dados.atualizar_plano_empresa('user-7', 'professional')
        dados.atualizar_plano_empresa('user-8', 'free')
        # Forca horarios 00:00-23:59 todos os dias para teste deterministico de aberto
        sempre_aberto = [
            {'dia_semana': d, 'inicio': '00:00', 'fim': '23:59'} for d in range(7)
        ]
        for emp_id in ('user-2', 'user-7', 'user-8'):
            for pt in dados.buscar_todos_pontos_empresa(emp_id):
                dados.atualizar_config_ponto_empresa(
                    pt['id'], emp_id, horario_funcionamento=sempre_aberto
                )
    finally:
        dados.conn.close()

    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    # Posicao muito proxima a TechLixo (user-7, professional: -7.2071, -39.3152)
    resp = client.get(
        '/api/v1/pontos-coleta?lat=-7.2075&lng=-39.3155&raio_km=5',
        headers=h_cid,
    )
    assert resp.status_code == 200
    body = resp.get_json()
    assert body['raio_km'] == 5.0
    assert body['total_geral'] == 3
    # Crato (-7.2295, -39.4187) fica a ~11.6 km -> fora do raio de 5 km
    assert body['total_fora_do_raio'] == 1
    assert len(body['pontos']) == 2

    # Lista principal ordenada por PROXIMIDADE: TechLixo mais perto que Recicla Kariri
    nomes_proximos = [p['nome'] for p in body['pontos']]
    assert 'TechLixo' in nomes_proximos[0]
    assert body['pontos'][0]['distancia_km'] < body['pontos'][1]['distancia_km']
    assert body['pontos'][0]['aberto_agora'] is True
    assert body['pontos'][0]['latitude'] is not None
    assert body['pontos'][0]['longitude'] is not None

    # Lista de RECOMENDADOS ordenada por PLANO: Enterprise (Recicla Kariri) antes de Professional (TechLixo)
    recs = body['recomendados']
    assert len(recs) == 2
    assert recs[0]['plano_empresa'] == 'enterprise'
    assert recs[0]['destaque_nivel'] == 2
    assert recs[0]['destaque_selo'] == 'Destaque'
    assert recs[1]['plano_empresa'] == 'professional'
    assert recs[1]['destaque_nivel'] == 1
    assert recs[1]['destaque_selo'] == 'Recomendado'

    # Sem limite de raio -> inclui GreenCycle (free), mas free NAO entra em recomendados
    resp_all = client.get(
        '/api/v1/pontos-coleta?lat=-7.2075&lng=-39.3155',
        headers=h_cid,
    )
    body_all = resp_all.get_json()
    assert len(body_all['pontos']) == 3
    assert all(r['plano_empresa'] != 'free' for r in body_all['recomendados'])


def test_empresa_controla_optin_destaque_conforme_plano(tmp_path, monkeypatch):
    db_path = tmp_path / 'ecotech_optin.db'
    monkeypatch.setenv('ECOTECH_DB_PATH', str(db_path))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    app = criar_app()
    client = app.test_client()

    dados = Dados(str(db_path))
    try:
        dados.atualizar_plano_empresa('user-2', 'enterprise')
        dados.atualizar_plano_empresa('user-8', 'free')
    finally:
        dados.conn.close()

    # Enterprise pode desligar e religar o destaque no mapa
    h_ent = _login(client, 'empresa', '11222333000181', 'empresa123')
    pts_ent = client.get('/api/v1/empresa/pontos', headers=h_ent).get_json()['pontos']
    pid_ent = pts_ent[0]['id']
    assert pts_ent[0]['permite_destaque'] is True
    assert pts_ent[0]['destaque_ativo'] is True

    off = client.patch(
        f'/api/v1/empresa/pontos/{pid_ent}',
        headers=h_ent,
        json={'destaque_busca': False},
    )
    assert off.status_code == 200
    assert off.get_json()['destaque_busca'] is False
    assert off.get_json()['destaque_ativo'] is False

    on = client.patch(
        f'/api/v1/empresa/pontos/{pid_ent}',
        headers=h_ent,
        json={'destaque_busca': True},
    )
    assert on.status_code == 200
    assert on.get_json()['destaque_ativo'] is True

    # Free NAO pode ativar destaque (recebe 403 com upgrade=True)
    h_free = _login(client, 'empresa', '33000167000101', 'greencycle123')
    pts_free = client.get('/api/v1/empresa/pontos', headers=h_free).get_json()['pontos']
    pid_free = pts_free[0]['id']
    assert pts_free[0]['permite_destaque'] is False
    assert pts_free[0]['destaque_ativo'] is False

    bloqueado = client.patch(
        f'/api/v1/empresa/pontos/{pid_free}',
        headers=h_free,
        json={'destaque_busca': True},
    )
    assert bloqueado.status_code == 403
    assert bloqueado.get_json().get('upgrade') is True
