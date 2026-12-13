"""Testes de integração da API para lembrar-me (30d), refresh, logout, reset de senha, rate limit e CNPJ alfanumérico."""

import sqlite3

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'sessao_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-sessao-32-bytes-ok-123')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-sessao-32-bytes-ok-123456')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def test_cadastro_publico_exige_perfil_e_aceite_validos(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    cadastro = {
        'tipo': 'cidadao', 'nome': 'Pessoa', 'cpf': '52998224725',
        'email': 'pessoa@example.com', 'senha': 'segredo', 'senha_confirmacao': 'segredo',
    }
    for campos in ({}, {'aceite_termos': 'false'},
                   {'aceite_termos': True, 'tipo': 'administrador'},
                   {'aceite_termos': True, 'termos_versao': 'antiga'}):
        resp = client.post('/api/v1/auth/registrar', json=cadastro | campos)
        assert resp.status_code == 400
    cadastro['aceite_termos'] = True
    assert client.post('/api/v1/auth/registrar', json=cadastro).status_code == 200
    repetido = cadastro | {'email': 'duplicado@example.com'}
    resp = client.post('/api/v1/auth/registrar', json=repetido)
    assert resp.status_code == 400
    assert 'UNIQUE' not in resp.get_json()['erro']


def test_api_valida_corpo_paginacao_e_perfil_do_token(tmp_path, monkeypatch):
    from ecotech.infrastructure.api import gerar_token

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    for corpo in ([], 'texto', {'credencial': [1]}, {'senha': 123}):
        resp = client.post('/api/v1/auth/login', json=corpo)
        assert resp.is_json and resp.status_code == 400
    grande = client.post('/api/v1/auth/login', json={'senha': 'a' * 262144})
    assert grande.status_code == 413 and grande.is_json
    with app.app_context():
        token = gerar_token('user-1', 'João', 'administrador')
    hdr = {'Authorization': f'Bearer {token}'}
    assert client.get('/api/v1/admin/usuarios', headers=hdr).status_code == 401
    resp = client.get('/api/v1/notificacoes?pagina=999999999999999999999999')
    assert resp.status_code == 400
    assert 'no-store' in resp.headers['Cache-Control']


def test_api_lembrar_me_refresh_e_revogacao_no_logout(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()

    # Sem lembrar_me -> nao emite refresh_token
    sem = client.post('/api/v1/auth/login', json={
        'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'cidadao123',
        'lembrar_me': False,
    })
    assert sem.status_code == 200
    assert 'refresh_token' not in sem.get_json()

    # Com lembrar_me -> emite refresh_token 30 dias
    com = client.post('/api/v1/auth/login', json={
        'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'cidadao123',
        'lembrar_me': True,
    })
    assert com.status_code == 200
    body = com.get_json()
    assert body['lembrar_me'] is True
    assert body['refresh_token']
    assert body['refresh_expires_in'] == 30 * 86400

    # Refresh rotaciona e gera novo par de tokens
    ref = client.post('/api/v1/auth/refresh', json={'refresh_token': body['refresh_token']})
    assert ref.status_code == 200, ref.get_json()
    ref_body = ref.get_json()
    assert ref_body['refresh_token'] != body['refresh_token']

    # Logout revoga o access_token e o refresh_token imediatamente
    out = client.post(
        '/api/v1/auth/logout',
        headers={'Authorization': f'Bearer {ref_body["access_token"]}'},
        json={'refresh_token': ref_body['refresh_token']},
    )
    assert out.status_code == 200

    # Access token antigo agora da 401
    me = client.get(
        '/api/v1/auth/me',
        headers={'Authorization': f'Bearer {ref_body["access_token"]}'},
    )
    assert me.status_code == 401

    # Refresh token antigo agora da 401
    ref_again = client.post('/api/v1/auth/refresh', json={'refresh_token': ref_body['refresh_token']})
    assert ref_again.status_code == 401


def test_api_esqueci_e_redefinir_senha_revoga_sessao_anterior(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()

    login1 = client.post('/api/v1/auth/login', json={
        'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'cidadao123',
    })
    token_antigo = login1.get_json()['access_token']
    me1 = client.get('/api/v1/auth/me', headers={'Authorization': f'Bearer {token_antigo}'})
    assert me1.status_code == 200
    email = client.get('/api/v1/perfil', headers={'Authorization': f'Bearer {token_antigo}'}).get_json()['usuario']['email']

    # Solicita reset -> código numérico curto de 6 dígitos
    esqueci = client.post('/api/v1/auth/esqueci-senha', json={'email': email})
    assert esqueci.status_code == 200
    reset_token = esqueci.get_json()['reset_token_dev']
    assert len(reset_token) == 6 and reset_token.isdigit()

    # Redefine senha
    redef = client.post('/api/v1/auth/redefinir-senha', json={
        'token': reset_token,
        'nova_senha': 'NovaSenha2026!',
        'nova_senha_confirmacao': 'NovaSenha2026!',
    })
    assert redef.status_code == 200

    # Token antigo foi revogado
    me_revogado = client.get('/api/v1/auth/me', headers={'Authorization': f'Bearer {token_antigo}'})
    assert me_revogado.status_code == 401

    # Novo login com senha nova funciona
    login2 = client.post('/api/v1/auth/login', json={
        'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'NovaSenha2026!',
    })
    assert login2.status_code == 200


def test_api_cadastro_e_login_empresa_com_cnpj_alfanumerico_e_rate_limit(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()

    cad = client.post('/api/v1/auth/registrar', json={
        "aceite_termos": True,
        'tipo': 'empresa',
        'nome': 'Alfa Reciclagem',
        'razao_social': 'Alfa Reciclagem LTDA',
        'email': 'alfa2026@ecotech.test',
        'cnpj': '12.abc.345/01de-35',
        'senha': 'senha123',
        'senha_confirmacao': 'senha123',
    })
    assert cad.status_code in (200, 201), cad.get_json()

    login = client.post('/api/v1/auth/login', json={
        'tipo': 'empresa',
        'credencial': '12.abc.345/01de-35',
        'senha': 'senha123',
    })
    assert login.status_code == 200, login.get_json()

    # Rate limit apos 5 tentativas invalidas
    for _ in range(5):
        r = client.post('/api/v1/auth/login', json={
            'tipo': 'empresa', 'credencial': '12ABC34501DE35', 'senha': 'errada',
        })
        assert r.status_code == 401
    bloqueado = client.post('/api/v1/auth/login', json={
        'tipo': 'empresa', 'credencial': '12ABC34501DE35', 'senha': 'senha123',
    })
    assert bloqueado.status_code == 429
