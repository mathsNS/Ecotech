"""Testes da Central Administrativa Acionável de Inconsistências."""

import sqlite3
from datetime import datetime

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'admin_inconsistencias.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-admin-inc-32-bytes')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-admin-inc-32-bytes-ok1')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_conciliacao_compara_reservas_repasses_e_legado_sem_alterar_saldos(tmp_path, monkeypatch):
    from ecotech.infrastructure.persistence.dados import Dados

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    admin = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')
    empresa = _login(client, 'empresa', '11222333000181', 'empresa123')
    assert client.get('/api/v1/admin/inconsistencias', headers=empresa).status_code == 403
    db = Dados()
    db.registrar_credito_coleta_ledger('user-1', 'pendente', 120, 3)
    db.registrar_credito_coleta_ledger('user-1', 'liberado', 200, 3)
    db.registrar_ajuste_override_ledger('user-1', 'liberado', 150, 'Antes')
    db.liquidar_repasse_coleta('liberado', 'empresa')
    db.registrar_ajuste_override_ledger('user-1', 'liberado', -50, 'Depois')
    db.registrar_saque_atomico('valido', 'user-1', 10, 'Pix', '12/12/2026', '15:00', 'pendente')
    db.atualizar_status_saque_admin('valido', 'admin', 'estornar', motivo='Cancelado')
    db.salvar_saque('sem-reserva', 'user-1', 5, 'Pix', '12/12/2026', '16:00', 'pendente')
    db.salvar_entrega('legado', 'user-1', 15, 'Recicla', '12/12/2026', '11:00', 'finalizado')
    db.registrar_credito_coleta_ledger('user-1', 'divergente', 100, 3)
    db.liquidar_repasse_coleta('divergente', 'empresa')
    with db.conn:
        db.conn.execute("""
            UPDATE lancamento_financeiro SET valor_centavos = 999
            WHERE solicitacao_id = 'divergente' AND tipo = 'LIBERACAO_REPASSE'
        """)
    antes = db.obter_resumo_ledger_cidadao('user-1')
    resposta = client.get('/api/v1/admin/inconsistencias', headers=admin).get_json()
    painel = resposta['conciliacao_financeira']
    itens = {item['referencia']: item for item in painel['itens']}
    assert painel['total'] == resposta['resumo']['divergencias_financeiras']
    assert itens['sem-reserva']['grupo'] == 'reserva'
    assert itens['legado']['grupo'] == 'historico'
    assert itens['divergente']['valor_referencia'] == 10
    assert itens['divergente']['valor_registrado'] == 9.99
    assert {'pendente', 'liberado', 'valido'}.isdisjoint(itens)
    assert 'chave_pix' not in str(painel)
    assert db.obter_resumo_ledger_cidadao('user-1') == antes


def test_central_inconsistencias_consolida_e_resolve_subfaturamento(tmp_path, monkeypatch):
    import ecotech.infrastructure.persistence.dados as dados_mod

    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    assert client.get('/api/v1/admin/inconsistencias', headers=h_cid).status_code == 403

    db = dados_mod.Dados()
    agora = datetime.now().isoformat(timespec='seconds')
    # Semeia uma solicitacao em disputa de peso + um alerta de subfaturamento + um saque pendente
    sol_existente = db.conn.execute(
        "SELECT id FROM solicitacao_descarte LIMIT 1"
    ).fetchone()['id']
    with db.conn:
        db.conn.execute(
            """
            UPDATE solicitacao_descarte
            SET status_peso = 'em_disputa', peso_contestacao_motivo = 'Balanca divergente',
                alerta_subfaturamento = 1
            WHERE id = ?
            """,
            (sol_existente,),
        )
        db.conn.execute(
            """
            INSERT INTO alerta_subfaturamento(
                id, solicitacao_id, empresa_id, classe,
                valor_proposto_centavos, valor_final_centavos, mediana_classe_centavos,
                motivo, resolvido, criado_em
            ) VALUES('alerta-inc-1', ?, 'user-2', 'telefonia', 10000, 4000, 9000, 'Queda > 30%', 0, ?)
            """,
            (sol_existente, agora),
        )
        db.conn.execute(
            """
            INSERT INTO saque(id, id_usuario, valor, metodo, data, hora, status, titular, criado_em, chave_pix)
            VALUES('saq-inc-1', 'user-1', 25.0, 'Pix', '01/12/2026', '09:00', 'pendente', 'Joao Silva', ?, 'joao@pix.br')
            """,
            (agora,),
        )

    resp = client.get('/api/v1/admin/inconsistencias', headers=h_adm)
    assert resp.status_code == 200
    body = resp.get_json()
    assert body['resumo']['disputas_peso'] >= 1
    assert body['resumo']['saques_pendentes'] >= 1
    assert body['resumo']['alertas_subfaturamento'] == 1
    assert body['resumo']['total_pendencias'] >= 3

    # Tambem embutido em /admin/despacho
    desp = client.get('/api/v1/admin/despacho', headers=h_adm)
    assert desp.status_code == 200
    assert desp.get_json()['acionavel'] is True
    assert desp.get_json()['inconsistencias']['resumo']['alertas_subfaturamento'] == 1

    # Admin resolve alerta de subfaturamento
    res = client.post(
        '/api/v1/admin/subfaturamento/alerta-inc-1/resolver',
        headers=h_adm,
        json={'nota': 'Justificativa tecnica validada'},
    )
    assert res.status_code == 200
    assert res.get_json()['resolvido'] is True

    apos = client.get('/api/v1/admin/inconsistencias', headers=h_adm).get_json()
    assert apos['resumo']['alertas_subfaturamento'] == 0
