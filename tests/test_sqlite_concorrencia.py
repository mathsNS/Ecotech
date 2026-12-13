"""Testes de concorrência multithread no SQLite (evita falsos 401 e InterfaceError)."""

from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
import sqlite3

from ecotech.infrastructure.web import criar_app


def test_workers_reservam_limite_e_liquidam_uma_unica_vez(tmp_path, monkeypatch):
    from ecotech.domain.usuarios import Cidadao
    from ecotech.infrastructure.persistence.dados import Dados

    monkeypatch.chdir(tmp_path)
    workers = [Dados(), Dados()]
    db = workers[0]
    db.salvar_cidadao(Cidadao('cid', 'Ana', 'ana@example.org', '12345678909'))
    db.registrar_credito_coleta_ledger('cid', 'coleta', 100, 1)
    barreira = Barrier(8, timeout=10)

    def disputar(i):
        worker = workers[i % 2]
        barreira.wait()
        autorizado = worker.consumir_tentativa_rate_limit('teste', 5, 300)
        repasse = worker.liquidar_repasse_coleta('coleta', 'empresa')
        return autorizado, repasse['repetido']

    with ThreadPoolExecutor(max_workers=8) as pool:
        resultados = list(pool.map(disputar, range(8)))
    assert sum(permitido for permitido, _ in resultados) == 5
    assert sum(repetido for _, repetido in resultados) == 7
    assert db.obter_resumo_ledger_cidadao('cid')['saldo_disponivel'] == 10


def test_requisicoes_autenticadas_concorrentes_nao_causam_interface_error_nem_401(
    tmp_path, monkeypatch
):
    db_path = str(tmp_path / 'concorrencia.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-concorrencia-32-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-concorrencia-32-ok-123')
    app = criar_app()
    app.config['TESTING'] = True

    c_login = app.test_client()
    login = c_login.post('/api/v1/auth/login', json={
        'tipo': 'cidadao',
        'credencial': '12345678909',
        'senha': 'cidadao123',
    })
    assert login.status_code == 200
    headers = {'Authorization': f'Bearer {login.get_json()["access_token"]}'}

    rotas = [
        '/api/v1/dashboard',
        '/api/v1/badges',
        '/api/v1/perfil',
        '/api/v1/carteira',
        '/api/v1/notificacoes',
        '/api/v1/entregas',
    ] * 4  # 24 requisicoes simultaneas em threads diferentes

    def _chamar(rota):
        cli = app.test_client()
        resp = cli.get(rota, headers=headers)
        return rota, resp.status_code

    with ThreadPoolExecutor(max_workers=8) as pool:
        resultados = list(pool.map(_chamar, rotas))

    falhas = [(r, st) for r, st in resultados if st != 200]
    assert falhas == [], f'Falhas concorrentes detectadas: {falhas}'
