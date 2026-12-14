"""Testes da API de Gamificação: Tiers, Check-in, Missões, Conquistas, Recompensas e Ranking."""

from __future__ import annotations

import sqlite3
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'gamificacao.db')
    orig_connect = sqlite3.connect
    monkeypatch.setattr(
        'ecotech.infrastructure.persistence.dados.sqlite3.connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'segredo-jwt-gamificacao-32-chars!!')
    app = criar_app()
    app.config['TESTING'] = True
    return app, db_path


def _login(client, tipo: str, credencial: str, senha: str) -> dict[str, str]:
    resp = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': credencial, 'senha': senha},
    )
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f"Bearer {resp.get_json()['access_token']}"}


def test_resgates_concorrentes_preservam_saldo_tier_e_selo_unico(tmp_path, monkeypatch):
    app, path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    headers = _login(client, 'cidadao', '12345678909', 'cidadao123')

    def resgatar(codigo, chaves):
        barreira = Barrier(2, timeout=10)

        def enviar(chave):
            barreira.wait()
            return app.test_client().post(
                f'/api/v1/gamificacao/recompensas/{codigo}/resgatar',
                headers=headers, json={'id_cliente': chave},
            )

        with ThreadPoolExecutor(max_workers=2) as pool:
            return list(pool.map(enviar, chaves))

    with sqlite3.connect(path) as conn:
        conn.execute("UPDATE cidadao SET pontos = 300 WHERE id_usuario = 'user-1'")
    pedidos = resgatar('plantio_arvore_nativa', ['a', 'b'])
    assert sorted(r.status_code for r in pedidos) == [201, 400]
    with sqlite3.connect(path) as conn:
        conn.execute("UPDATE cidadao SET pontos = 1500 WHERE id_usuario = 'user-1'")
    repetidos = resgatar('cupom_cafe_verde', ['c', 'c'])
    assert sorted(r.status_code for r in repetidos) == [200, 201]
    assert len({r.get_json()['resgate']['codigo_voucher'] for r in repetidos}) == 1
    selos = resgatar('selo_embaixador_verde', ['d', 'e'])
    assert sorted(r.status_code for r in selos) == [201, 409]
    painel = client.get('/api/v1/gamificacao', headers=headers).get_json()
    assert painel['tier']['nome'] == 'Platina'
    assert painel['resumo']['saldo_ecopoints'] == 600
    niveis = painel['tier']['niveis']
    assert [n.get('pontos_ao_alcancar') for n in niveis] == [None, 300, 1500, 1500]
    assert niveis[1]['alcancado_em'] <= niveis[3]['alcancado_em']
    carteira = client.get('/api/v1/carteira', headers=headers).get_json()
    assert carteira['saldo'] == 0
    assert carteira['ecopoints'] == 600


def test_historico_niveis_usa_bonus_e_coletas_sem_somar_duas_bases(tmp_path, monkeypatch):
    from ecotech.infrastructure.persistence.dados import Dados

    app, _ = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    headers = _login(client, 'cidadao', '12345678909', 'cidadao123')
    db = Dados()
    db.registrar_credito_coleta_ledger('user-1', 'coleta-x', 100, 30, agora='2026-03-02T11:45:00-03:00')
    with db.conn:
        db.conn.execute("""
            INSERT INTO gamificacao_movimento(
                id, usuario_id, tipo, referencia_id, pontos_delta, descricao, criado_em
            ) VALUES ('m1', 'user-1', 'MISSAO_RESGATADA', 'r1', 300, 'Missão', '2026-03-03T22:00:00Z')
        """)
    painel = client.get('/api/v1/gamificacao', headers=headers).get_json()
    niveis = painel['tier']['niveis']
    assert niveis[1]['alcancado_em'] == '2026-03-02T11:45:00'
    assert niveis[2]['alcancado_em'] == '2026-03-03T19:00:00'
    assert niveis[2]['pontos_ao_alcancar'] == 610
    assert not niveis[3]['alcancado']


def test_gamificacao_painel_checkin_e_multiplicador_tier(tmp_path, monkeypatch):
    app, _ = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    hdr_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    # Empresa não pode acessar gamificação do cidadão
    assert client.get('/api/v1/gamificacao', headers=hdr_emp).status_code == 403

    r0 = client.get('/api/v1/gamificacao', headers=hdr_cid)
    assert r0.status_code == 200
    painel0 = r0.get_json()
    assert painel0['tier']['nome'] in {'Bronze', 'Prata', 'Ouro', 'Platina'}
    assert len(painel0['tier']['niveis']) == 4
    assert len(painel0['checkin']['dias']) == 7
    assert painel0['checkin']['ja_fez_hoje'] is False
    assert len(painel0['missoes']) >= 5
    assert len(painel0['conquistas']) >= 6
    assert len(painel0['recompensas']) >= 5
    assert painel0['ranking']['total_participantes'] >= 1
    assert any(item['eh_voce'] for item in painel0['ranking']['itens'])

    saldo_antes = painel0['resumo']['saldo_ecopoints']
    carteira_antes = client.get('/api/v1/carteira', headers=hdr_cid).get_json()['saldo']

    # Check-in diário credita pontos com multiplicador do Tier e não mexe no saldo Pix
    r_chk = client.post('/api/v1/gamificacao/checkin', headers=hdr_cid)
    assert r_chk.status_code == 200
    data_chk = r_chk.get_json()
    ganhos = data_chk['registro']['pontos_ganhos']
    assert ganhos >= 10
    assert data_chk['painel']['checkin']['ja_fez_hoje'] is True
    assert data_chk['painel']['checkin']['streak_atual'] == 1
    assert data_chk['painel']['resumo']['saldo_ecopoints'] == saldo_antes + ganhos

    # Segundo check-in no mesmo dia é bloqueado (409)
    assert client.post('/api/v1/gamificacao/checkin', headers=hdr_cid).status_code == 409

    # Saldo em R$ da carteira permanece intacto!
    carteira_depois = client.get('/api/v1/carteira', headers=hdr_cid).get_json()['saldo']
    assert carteira_depois == carteira_antes


def test_gamificacao_resgate_missao_e_recompensa_sem_rebaixar_tier(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    cid_id = conn.execute(
        "SELECT id_usuario FROM cidadao WHERE cpf = '12345678909'"
    ).fetchone()['id_usuario']
    # Define 350 pontos (Tier Prata, multiplicador 1.15x) e garante solicitação finalizada
    conn.execute('UPDATE cidadao SET pontos = 350 WHERE id_usuario = ?', (cid_id,))
    sol_row = conn.execute(
        'SELECT id FROM solicitacao_descarte WHERE id_usuario = ? LIMIT 1',
        (cid_id,),
    ).fetchone()
    assert sol_row is not None
    conn.execute(
        "UPDATE solicitacao_descarte SET estado = 'Reciclado', peso_confirmado_kg = 6.0 WHERE id = ?",
        (sol_row['id'],),
    )
    conn.commit()
    conn.close()

    # Recria app apontando para o mesmo banco para recarregar estado das solicitações
    app2 = criar_app()
    app2.config['TESTING'] = True
    client2 = app2.test_client()
    hdr_cid2 = _login(client2, 'cidadao', '12345678909', 'cidadao123')

    painel = client2.get('/api/v1/gamificacao', headers=hdr_cid2).get_json()
    assert painel['tier']['nome'] == 'Prata'
    assert painel['tier']['multiplicador'] == 1.15
    missao_1 = next(m for m in painel['missoes'] if m['codigo'] == 'primeiro_descarte')
    assert missao_1['status'] == 'pronta_para_resgate'
    assert missao_1['recompensa_total'] == round(80 * 1.15)

    # Missão ainda incompleta retorna 400
    r_inc = client2.post(
        '/api/v1/gamificacao/missoes/reciclar_15_aparelhos/resgatar',
        headers=hdr_cid2,
    )
    assert r_inc.status_code == 400

    # Resgata missão pronta e verifica idempotência
    r_m = client2.post(
        '/api/v1/gamificacao/missoes/primeiro_descarte/resgatar',
        headers=hdr_cid2,
    )
    assert r_m.status_code == 200
    assert r_m.get_json()['registro']['pontos_ganhos'] == round(80 * 1.15)
    assert client2.post(
        '/api/v1/gamificacao/missoes/primeiro_descarte/resgatar',
        headers=hdr_cid2,
    ).status_code == 409

    # Resgata recompensa (plantio de árvore — 300 EcoPoints): reduz saldo disponível, mas NÃO rebaixa o Tier!
    saldo_pix_antes = client2.get('/api/v1/carteira', headers=hdr_cid2).get_json()['saldo']
    r_rec = client2.post(
        '/api/v1/gamificacao/recompensas/plantio_arvore_nativa/resgatar',
        headers=hdr_cid2,
    )
    assert r_rec.status_code == 201
    resg = r_rec.get_json()
    assert resg['resgate']['codigo_voucher'].startswith('ECO-ARVORE-')
    painel_pos = resg['painel']
    assert painel_pos['tier']['nome'] == 'Prata'
    assert painel_pos['resumo']['ecopoints_gastos'] == 300
    assert painel_pos['resumo']['saldo_ecopoints'] == painel_pos['resumo']['ecopoints_acumulados'] - 300
    assert len(painel_pos['resgates']) == 1
    perfil = client2.get('/api/v1/perfil', headers=hdr_cid2).get_json()['resumo']
    assert perfil['pontos'] == painel_pos['resumo']['saldo_ecopoints']
    assert perfil['tier']['nome'] == 'Prata'
    assert perfil['tier']['progresso_pct'] == painel_pos['tier']['progresso_pct']
    assert perfil['rank'] == painel_pos['ranking']['minha_posicao']

    # Saldo Pix não foi alterado pelo resgate de EcoPoints!
    saldo_pix_depois = client2.get('/api/v1/carteira', headers=hdr_cid2).get_json()['saldo']
    assert saldo_pix_depois == saldo_pix_antes

    # Tentativa de resgatar recompensa sem saldo suficiente retorna 400
    r_sem_saldo = client2.post(
        '/api/v1/gamificacao/recompensas/selo_pioneiro_circular/resgatar',
        headers=hdr_cid2,
    )
    assert r_sem_saldo.status_code == 400


def test_selo_exclusivo_permite_apenas_um_resgate_e_desbloqueia_conquista(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    cid_id = conn.execute(
        "SELECT id_usuario FROM cidadao WHERE cpf = '12345678909'"
    ).fetchone()['id_usuario']
    conn.execute('UPDATE cidadao SET pontos = 900 WHERE id_usuario = ?', (cid_id,))
    conn.commit()
    conn.close()

    client = app.test_client()
    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')

    r1 = client.post(
        '/api/v1/gamificacao/recompensas/selo_embaixador_verde/resgatar',
        headers=hdr_cid,
    )
    assert r1.status_code == 201
    conquistas = r1.get_json()['painel']['conquistas']
    selo = next(c for c in conquistas if c['codigo'] == 'selo_embaixador_verde')
    assert selo['desbloqueada'] is True

    # Não permite resgatar o mesmo selo exclusivo duas vezes
    r2 = client.post(
        '/api/v1/gamificacao/recompensas/selo_embaixador_verde/resgatar',
        headers=hdr_cid,
    )
    assert r2.status_code == 409
