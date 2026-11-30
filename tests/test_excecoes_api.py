"""Testes de integração da API (/api/v1) e Web para cancelamento, desistência e no-show."""

import sqlite3
from datetime import datetime, timedelta

from ecotech.infrastructure.web import criar_app


def _criar_app_teste(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'excecoes_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-etapa4-com-32-bytes-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-etapa4-com-32-bytes-ok')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login_api(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo,
        'credencial': credencial,
        'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def _criar_solicitacao_ponto_api(client, headers_cid):
    pontos = client.get('/api/v1/pontos-coleta', headers=headers_cid).get_json()['pontos']
    ponto_id = pontos[0]['id']
    amanha = datetime.now() + timedelta(days=2)
    if amanha.weekday() == 6:
        amanha += timedelta(days=1)
    resp = client.post(
        '/api/v1/solicitacoes',
        headers=headers_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'celular',
            'subcategoria': 'smartphone_medio',
            'nome': 'Celular Teste',
            'marca': 'Samsung',
            'modelo': 'A54',
            'ano_fabricacao': '2024',
            'peso_kg': '2.5',
            'quantidade': '1',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert resp.status_code == 201, resp.get_json()
    return resp.get_json()


def test_api_cancelamento_cidadao_e_detalhes_com_ocorrencias(tmp_path, monkeypatch):
    app = _criar_app_teste(tmp_path, monkeypatch)
    client = app.test_client()
    headers_cid = _login_api(client, 'cidadao', '12345678909', 'cidadao123')

    sol = _criar_solicitacao_ponto_api(client, headers_cid)
    sol_id = sol['id']
    assert sol['acoes']['pode_cancelar'] is True

    resp = client.post(
        f'/api/v1/solicitacoes/{sol_id}/cancelar',
        headers=headers_cid,
        json={'motivo': 'Nao poderei comparecer'},
    )
    assert resp.status_code == 200, resp.get_json()
    data = resp.get_json()
    assert data['estado'] == 'Cancelado'
    assert data['motivo'] == 'Nao poderei comparecer'

    detalhes = client.get(f'/api/v1/solicitacoes/{sol_id}', headers=headers_cid).get_json()
    assert detalhes['estado'] == 'Cancelado'
    assert detalhes['motivo_cancelamento'] == 'Nao poderei comparecer'
    assert detalhes['acoes']['pode_cancelar'] is False
    assert len(detalhes['ocorrencias']) == 1
    assert detalhes['ocorrencias'][0]['tipo'] == 'CANCELAMENTO_CIDADAO'

    resp2 = client.post(
        f'/api/v1/solicitacoes/{sol_id}/cancelar',
        headers=headers_cid,
        json={'motivo': 'Duplicado'},
    )
    assert resp2.status_code == 400


def test_api_noshow_e_desistencia_empresa_validam_motivo_e_permissoes(tmp_path, monkeypatch):
    app = _criar_app_teste(tmp_path, monkeypatch)
    client = app.test_client()
    headers_cid = _login_api(client, 'cidadao', '12345678909', 'cidadao123')
    headers_emp = _login_api(client, 'empresa', '11222333000181', 'empresa123')
    headers_adm = _login_api(client, 'administrador', 'admin@ecotech.com', 'admin123')

    sol = _criar_solicitacao_ponto_api(client, headers_cid)
    sol_id = sol['id']

    resp_sem_motivo = client.post(
        f'/api/v1/solicitacoes/{sol_id}/noshow',
        headers=headers_cid,
        json={'motivo': ''},
    )
    assert resp_sem_motivo.status_code == 400

    resp_ns = client.post(
        f'/api/v1/solicitacoes/{sol_id}/noshow',
        headers=headers_cid,
        json={'motivo': 'Ponto estava fechado no horario'},
    )
    assert resp_ns.status_code == 200, resp_ns.get_json()
    assert resp_ns.get_json()['noshow_count'] == 1

    resp_forbid = client.post(
        f'/api/v1/solicitacoes/{sol_id}/desistir',
        headers=headers_cid,
        json={'motivo': 'Teste'},
    )
    assert resp_forbid.status_code == 403

    resp_emp_cancel = client.post(
        f'/api/v1/solicitacoes/{sol_id}/cancelar',
        headers=headers_emp,
        json={'motivo': 'Teste'},
    )
    assert resp_emp_cancel.status_code == 403

    resp_adm_vazio = client.post(
        f'/api/v1/solicitacoes/{sol_id}/cancelar',
        headers=headers_adm,
        json={'motivo': ''},
    )
    assert resp_adm_vazio.status_code == 400

    resp_adm_ok = client.post(
        f'/api/v1/solicitacoes/{sol_id}/cancelar',
        headers=headers_adm,
        json={'motivo': 'Cancelamento administrativo por auditoria'},
    )
    assert resp_adm_ok.status_code == 200, resp_adm_ok.get_json()
    assert resp_adm_ok.get_json()['estado'] == 'Cancelado'
