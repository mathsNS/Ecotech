"""Testes de paridade Web: CRUD de pontos, criação de usuário Admin e limpeza do saque Pix."""

import re
import sqlite3

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'web_paridade.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-web-paridade-32-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-web-paridade-32-ok-123')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _csrf(html: str) -> str:
    m = re.search(r'name="_csrf_token"\s+value="([^"]+)"', html)
    assert m, 'CSRF token nao encontrado'
    return m.group(1)


def _login_web(client, tipo, credencial, senha):
    page = client.get('/login').get_data(as_text=True)
    token = _csrf(page)
    resp = client.post(
        '/login',
        data={
            '_csrf_token': token,
            'tipo': tipo,
            'credencial': credencial,
            'senha': senha,
        },
        follow_redirects=True,
    )
    assert resp.status_code == 200
    return token


def test_web_saque_limpo_sem_controles_mortos_e_registra_chave_pix(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    db = dados_mod.Dados()
    db.registrar_credito_coleta_ledger('user-1', 'coleta-teste', 400, 2)
    db.liquidar_repasse_coleta('coleta-teste', 'empresa')

    _login_web(client, 'cidadao', '12345678909', 'cidadao123')
    html = client.get('/saque').get_data(as_text=True)
    assert 'Cartão de crédito' not in html
    assert 'Doação (opcional)' not in html
    assert 'Salvar informações' not in html
    assert 'chave_pix' in html

    pedido = {
        '_csrf_token': _csrf(html),
        'id_cliente': re.search(r'name="id_cliente" value="([^"]+)"', html).group(1),
        'nome': 'Joao Silva',
        'chave_pix': 'joao@pix.org',
        'valor_saque': '15,00',
    }
    for _ in range(2):
        resp = client.post('/saque', data=pedido, follow_redirects=True)
        assert resp.status_code == 200
    assert len(db.buscar_saques_usuario('user-1')) == 1
    assert db.obter_resumo_ledger_cidadao('user-1')['saldo_disponivel'] == 25
    saque = db.conn.execute(
        "SELECT metodo, chave_pix, valor FROM saque WHERE id_usuario = 'user-1' ORDER BY criado_em DESC LIMIT 1"
    ).fetchone()
    assert saque is not None
    assert saque['metodo'] == 'Pix'
    assert saque['chave_pix'] == 'joao@pix.org'
    assert float(saque['valor']) == 15.0


def test_web_crud_pontos_empresa_e_criacao_usuario_admin(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    db = dados_mod.Dados()
    db.atualizar_plano_empresa('user-2', 'enterprise')

    token_emp = _login_web(client, 'empresa', '11222333000181', 'empresa123')
    criado = client.post(
        '/empresa/pontos/novo',
        data={
            '_csrf_token': token_emp,
            'nome': 'Ponto Web Filial',
            'endereco': 'Av Central, 500',
            'capacidade_kg': '350',
            'latitude': '-7.21',
            'longitude': '-39.31',
        },
        follow_redirects=True,
    )
    assert criado.status_code == 200
    ponto = db.conn.execute(
        "SELECT id, nome, ativo FROM ponto_coleta WHERE nome = 'Ponto Web Filial'"
    ).fetchone()
    assert ponto is not None

    with db.conn:
        db.conn.execute("""
            INSERT INTO solicitacao_descarte (
                id, id_usuario, id_ponto_coleta, estado, data_criacao, data_agendamento
            ) VALUES ('agendada', 'user-1', ?, 'SOLICITADO', '12/12/2026 14:00', '2026-12-15 16:30')
        """, (ponto['id'],))
    agenda = client.get('/empresa/pontos').get_data(as_text=True)
    assert '15/12/2026 16:30' in agenda

    client.post(
        f'/empresa/pontos/{ponto["id"]}/editar',
        data={
            '_csrf_token': token_emp,
            'nome': 'Ponto Web Editado',
            'endereco': 'Av Central, 501',
            'capacidade_kg': '400',
            'latitude': '-7.21',
            'longitude': '-39.31',
        },
        follow_redirects=True,
    )
    assert db.conn.execute(
        "SELECT nome FROM ponto_coleta WHERE id = ?", (ponto['id'],)
    ).fetchone()['nome'] == 'Ponto Web Editado'

    client.post(
        f'/empresa/pontos/{ponto["id"]}/atividade',
        data={'_csrf_token': token_emp, 'ativo': '0'},
        follow_redirects=True,
    )
    assert db.conn.execute(
        "SELECT ativo FROM ponto_coleta WHERE id = ?", (ponto['id'],)
    ).fetchone()['ativo'] == 0

    # Admin cria novo administrador na Web
    client.get('/logout')
    token_adm = _login_web(client, 'administrador', 'admin@ecotech.com', 'admin123')
    resp_adm = client.post(
        '/usuarios/novo',
        data={
            '_csrf_token': token_adm,
            'tipo': 'administrador',
            'nome': 'Admin Auditor Web',
            'email': 'auditor.web@ecotech.com',
            'senha': 'senhaSegura123',
            'nivel_acesso': '2',
        },
        follow_redirects=True,
    )
    assert resp_adm.status_code == 200
    novo_adm = db.conn.execute(
        "SELECT tipo, nome FROM usuario WHERE email = 'auditor.web@ecotech.com'"
    ).fetchone()
    assert novo_adm is not None
    assert novo_adm['tipo'] == 'administrador'
