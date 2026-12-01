"""Testes estruturais da configuração de container e worker de produção."""

from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent


def test_dockerfile_usa_gunicorn_usuario_nao_root_e_healthcheck():
    conteudo = (RAIZ / 'Dockerfile').read_text(encoding='utf-8')
    assert 'gunicorn' in conteudo
    assert 'wsgi:app' in conteudo
    assert 'run.py' not in conteudo
    assert 'USER ecotech' in conteudo
    assert 'HEALTHCHECK' in conteudo
    assert '/health' in conteudo


def test_dockerignore_exclui_env_mobile_bancos_e_documentos_internos():
    conteudo = (RAIZ / '.dockerignore').read_text(encoding='utf-8')
    for padrao in ('.env', 'mobile/', '*.db', 'PLANO_*.md', 'CREDENCIAIS*'):
        assert padrao in conteudo


def test_compose_define_website_healthcheck_e_worker_ofertas():
    conteudo = (RAIZ / 'compose.yml').read_text(encoding='utf-8')
    assert 'website:' in conteudo
    assert 'healthcheck:' in conteudo
    assert 'worker:' in conteudo
    assert 'processar-ofertas' in conteudo
    assert (RAIZ / 'wsgi.py').is_file()
