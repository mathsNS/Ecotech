"""Testes de conformidade LGPD: documentos legais, consentimento versionado e anonimização preservando MTRs."""

import sqlite3

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'lgpd.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-lgpd-32-bytes-ok-1')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-lgpd-32-bytes-ok-12345')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def test_lgpd_documentos_consentimento_e_anonimizacao_preservando_mtr(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()

    # Documentos publicos API e Web
    docs = client.get('/api/v1/legal/documentos')
    assert docs.status_code == 200
    assert docs.get_json()['termos_versao'] == '2026.1'
    assert 'backup' in docs.get_json()['aviso_limpeza_dados'].lower()
    assert client.get('/termos').status_code == 200
    assert client.get('/privacidade').status_code == 200

    # Recusa se aceite_termos for explicitamente False
    recusado = client.post('/api/v1/auth/registrar', json={
        'tipo': 'cidadao',
        'nome': 'Teste Sem Aceite',
        'email': 'semaceite@teste.com',
        'cpf': '52998224725',
        'senha': 'senha123',
        'senha_confirmacao': 'senha123',
        'aceite_termos': False,
    })
    assert recusado.status_code == 400

    # Cadastro com aceite grava versao e timestamp
    criado = client.post('/api/v1/auth/registrar', json={
        'tipo': 'cidadao',
        'nome': 'Maria LGPD',
        'email': 'maria.lgpd@teste.com',
        'cpf': '52998224725',
        'senha': 'senha123',
        'senha_confirmacao': 'senha123',
        'aceite_termos': True,
    })
    assert criado.status_code == 200, criado.get_json()
    uid = criado.get_json()['usuario']['id']
    headers = {'Authorization': f'Bearer {criado.get_json()["access_token"]}'}

    db = dados_mod.Dados()
    cons = db.buscar_consentimento_lgpd(uid)
    assert cons['termo_versao'] == '2026.1'
    assert cons['termo_aceito_em'] is not None

    # Exige senha atual correta (400 para não expirar sessão no app)
    err = client.post(
        '/api/v1/perfil/excluir-conta',
        headers=headers,
        json={'senha_atual': 'errada'},
    )
    assert err.status_code == 400

    # Cria solicitacao vinculada para garantir preservacao legal
    with db.conn:
        db.conn.execute("""
            INSERT INTO solicitacao_descarte(id, id_usuario, estado, data_criacao, nome_contato, endereco_coleta)
            VALUES('sol-lgpd-1', ?, 'RECICLADO', '2026-12-01T10:00:00', 'Maria LGPD', 'Rua Secreta, 10')
        """, (uid,))

        db.conn.execute("""
            UPDATE solicitacao_descarte SET latitude_coleta = -7, longitude_coleta = -39
            WHERE id = 'sol-lgpd-1'
        """)
    db.atualizar_pontos_cidadao(uid, 310)
    assert db.conn.execute(
        "SELECT 1 FROM historico_pontos_base WHERE usuario_id = ?", (uid,)
    ).fetchone()
    db.criar_token_reset_senha('maria.lgpd@teste.com')

    ok = client.post(
        '/api/v1/perfil/excluir-conta',
        headers=headers,
        json={'senha_atual': 'senha123', 'motivo': 'Exercicio de direito LGPD'},
    )
    assert ok.status_code == 200, ok.get_json()
    assert ok.get_json()['solicitacoes_preservadas'] == 1

    # Token antigo revogado imediatamente (401)
    assert client.get('/api/v1/auth/me', headers=headers).status_code == 401

    # Dados pessoais anonimizados e solicitacao/MTR preservada
    u_row = db.buscar_usuario(uid)
    assert u_row['ativo'] == 0
    assert not db.conn.execute(
        "SELECT 1 FROM historico_pontos_base WHERE usuario_id = ?", (uid,)
    ).fetchone()
    assert 'Maria' not in u_row['nome']
    assert u_row['email'].endswith('@ecotech.invalid')
    s_row = db.buscar_solicitacao('sol-lgpd-1')
    assert s_row is not None
    assert 'Rua Secreta' not in (s_row['endereco_coleta'] or '')
    assert s_row['latitude_coleta'] is None and s_row['longitude_coleta'] is None
    assert not db.conn.execute(
        "SELECT 1 FROM reset_senha_token WHERE usuario_id = ?", (uid,)
    ).fetchone()
    from ecotech.application.services import ServicoDescarte, ServicoUsuario, ServicoPontoColeta

    historico = ServicoDescarte(db, ServicoUsuario(db), ServicoPontoColeta(db))
    sol = historico.obter_solicitacao('sol-lgpd-1')
    assert sol.usuario.ativo is False
    assert sol.usuario.nome == u_row['nome']
