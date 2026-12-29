"""Testes do endpoint interno de cron (Cloudflare Worker Cron) e do entrypoint wsgi.py."""

from ecotech.infrastructure.web import criar_app


def test_cron_processar_ofertas_exige_segredo_valido(tmp_path, monkeypatch):
    monkeypatch.setenv('ECOTECH_DB_PATH', str(tmp_path / 'cron.db'))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'false')
    monkeypatch.delenv('ECOTECH_CRON_SECRET', raising=False)
    app = criar_app()
    client = app.test_client()

    # Sem segredo configurado -> 503
    r_503 = client.post('/api/v1/interno/processar-ofertas')
    assert r_503.status_code == 503

    # Com segredo configurado -> token errado retorna 401
    monkeypatch.setenv('ECOTECH_CRON_SECRET', 'segredo-cron-ecotech-teste-123456')
    r_401_vazio = client.post('/api/v1/interno/processar-ofertas')
    assert r_401_vazio.status_code == 401

    r_401_errado = client.post(
        '/api/v1/interno/processar-ofertas',
        headers={'X-Cron-Secret': 'token-errado'},
    )
    assert r_401_errado.status_code == 401

    # Token correto -> 200
    r_200 = client.post(
        '/api/v1/interno/processar-ofertas',
        headers={'X-Cron-Secret': 'segredo-cron-ecotech-teste-123456'},
    )
    assert r_200.status_code == 200
    body = r_200.get_json()
    assert body['ok'] is True
    assert isinstance(body['ativadas'], int)


def test_wsgi_expoe_app_e_application(tmp_path, monkeypatch):
    monkeypatch.setenv('ECOTECH_DB_PATH', str(tmp_path / 'wsgi.db'))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'false')
    import importlib
    import wsgi

    importlib.reload(wsgi)
    assert wsgi.app is wsgi.application


def test_raiz_redireciona_para_pwa_quando_public_app_url_configurado(tmp_path, monkeypatch):
    monkeypatch.setenv('ECOTECH_DB_PATH', str(tmp_path / 'redirect.db'))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'false')
    monkeypatch.setenv('ECOTECH_PUBLIC_APP_URL', 'https://ecotech-br.pages.dev')
    app = criar_app()
    client = app.test_client()

    resp = client.get('/', follow_redirects=False)
    assert resp.status_code == 302
    assert resp.headers['Location'] == 'https://ecotech-br.pages.dev'

    # Rotas legais e health continuam servidas normalmente
    assert client.get('/health').status_code == 200
    assert client.get('/privacidade').status_code == 200
