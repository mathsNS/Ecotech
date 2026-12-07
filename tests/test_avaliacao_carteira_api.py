"""Testes da avaliação de empresa (domiciliar vs ponto) e extrato detalhado da carteira."""

import sqlite3
from datetime import datetime, timedelta

from ecotech.infrastructure.web import criar_app


def _criar_app_isolado(tmp_path, monkeypatch, nome='avaliacao_carteira.db'):
    db_path = str(tmp_path / nome)
    orig_connect = sqlite3.connect

    def _connect(_path, *args, **kwargs):
        return orig_connect(db_path, *args, **kwargs)

    monkeypatch.setattr(sqlite3, 'connect', _connect)
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_ENV', 'development')
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-avaliacao-carteira-32-bytes!')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-avaliacao-carteira-32-bytes-ok!!')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': credencial, 'senha': senha},
    )
    assert resp.status_code == 200, resp.get_data(as_text=True)
    return resp.get_json()['access_token']


def _headers(token):
    return {'Authorization': f'Bearer {token}'}


def _inserir_solicitacoes_finalizadas(db_path):
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    ponto = conn.execute(
        "SELECT id, id_empresa FROM ponto_coleta LIMIT 1"
    ).fetchone()
    empresa_id = ponto['id_empresa']
    ids = {}
    with conn:
        for tipo_coleta in ('domiciliar', 'entrega_ponto'):
            sol_id = f'sol-aval-{tipo_coleta}'
            ponto_id = ponto['id'] if tipo_coleta == 'entrega_ponto' else None
            conn.execute(
                """
                INSERT INTO solicitacao_descarte (
                    id, id_usuario, empresa_responsavel_id, id_ponto_coleta,
                    estado, tipo_coleta, data_criacao, concluida_em
                ) VALUES (?, 'user-1', ?, ?, 'RECICLADO', ?, ?, ?)
                """,
                (
                    sol_id,
                    empresa_id,
                    ponto_id,
                    tipo_coleta,
                    (datetime.now() - timedelta(days=1)).isoformat(),
                    datetime.now().isoformat(),
                ),
            )
            conn.execute(
                """
                INSERT INTO lancamento_financeiro (
                    id, usuario_id, solicitacao_id, tipo, status, valor_centavos,
                    descricao, criado_em
                ) VALUES (?, 'user-1', ?, 'CREDITO_PENDENTE', 'pendente', 2500, 'Repasse pendente', ?)
                """,
                (f'lanc-{sol_id}', sol_id, datetime.now().isoformat()),
            )
            ids[tipo_coleta] = sol_id
    conn.close()
    return ids['domiciliar'], ids['entrega_ponto'], empresa_id


def test_avaliacao_empresa_domiciliar_e_ponto_e_extrato_carteira(
    tmp_path, monkeypatch
):
    db_path = str(tmp_path / 'avaliacao_carteira.db')
    _criar_app_isolado(tmp_path, monkeypatch)
    sol_dom, sol_ponto, emp_id = _inserir_solicitacoes_finalizadas(db_path)
    app = _criar_app_isolado(tmp_path, monkeypatch)
    client = app.test_client()
    tok_cidadao = _login(client, 'cidadao', '12345678909', 'cidadao123')
    tok_empresa = _login(client, 'empresa', '11222333000181', 'empresa123')

    # Detalhe indica pode_avaliar=True antes da avaliação
    det = client.get(
        f'/api/v1/solicitacoes/{sol_dom}', headers=_headers(tok_cidadao)
    )
    assert det.status_code == 200
    body_det = det.get_json()
    assert body_det['pode_avaliar_empresa'] is True
    assert body_det['avaliacao_empresa'] is None

    # Empresa não pode avaliar própria coleta
    resp_emp = client.post(
        f'/api/v1/solicitacoes/{sol_dom}/avaliacao',
        headers=_headers(tok_empresa),
        json={'nota': 5},
    )
    assert resp_emp.status_code == 403

    # Cidadão avalia coleta domiciliar com critérios específicos
    resp_dom = client.post(
        f'/api/v1/solicitacoes/{sol_dom}/avaliacao',
        headers=_headers(tok_cidadao),
        json={
            'nota': 5,
            'criterios': {
                'pontualidade': 5,
                'atendimento_coletor': 5,
                'transparencia_peso': 4,
                'organizacao_ponto': 1,  # ignorado por não ser domiciliar
            },
            'comentario': 'Coletor super pontual e educado!',
        },
    )
    assert resp_dom.status_code == 201, resp_dom.get_data(as_text=True)
    aval_dom = resp_dom.get_json()['avaliacao']
    assert aval_dom['tipo_coleta'] == 'domiciliar'
    assert aval_dom['nota'] == 5
    assert 'pontualidade' in aval_dom['criterios']
    assert 'organizacao_ponto' not in aval_dom['criterios']

    # Bloqueia avaliação duplicada
    resp_dup = client.post(
        f'/api/v1/solicitacoes/{sol_dom}/avaliacao',
        headers=_headers(tok_cidadao),
        json={'nota': 4},
    )
    assert resp_dup.status_code == 409

    # Cidadão avalia entrega em ponto com critérios de ponto
    resp_ponto = client.post(
        f'/api/v1/solicitacoes/{sol_ponto}/avaliacao',
        headers=_headers(tok_cidadao),
        json={
            'nota': 4,
            'criterios': {
                'organizacao_ponto': 5,
                'rapidez_atendimento': 4,
                'transparencia_peso': 4,
            },
            'comentario': 'Ponto limpo e rápido.',
        },
    )
    assert resp_ponto.status_code == 201
    aval_ponto = resp_ponto.get_json()['avaliacao']
    assert aval_ponto['tipo_coleta'] == 'entrega_ponto'
    assert aval_ponto['criterios']['organizacao_ponto'] == 5

    # Resumo de reputação da empresa contabiliza ambas as notas
    from ecotech.infrastructure.persistence.dados import Dados
    resumo = Dados().resumo_avaliacoes_empresa(emp_id)
    assert resumo['total'] == 2
    assert resumo['media'] == 4.5

    # Carteira retorna extrato detalhado para cards clicáveis
    carteira = client.get('/api/v1/carteira', headers=_headers(tok_cidadao))
    assert carteira.status_code == 200
    body = carteira.get_json()
    assert 'extrato_pendente' in body
    assert 'extrato_disponivel' in body
    assert len(body['extrato_pendente']) >= 2
    assert body['extrato_pendente'][0]['valor'] == 25.0
