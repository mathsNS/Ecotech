"""Testes dos documentos PDF corporativos: MTR redesenhado, CDF e Relatório PNRS PDF."""

import sqlite3
from datetime import date, timedelta

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / "documentos_pdf.db")
    orig_connect = sqlite3.connect
    monkeypatch.setattr(
        "ecotech.infrastructure.persistence.dados.sqlite3.connect",
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.setenv("ECOTECH_SEED_DEMO", "true")
    monkeypatch.setenv("ECOTECH_JWT_SECRET", "segredo-jwt-documentos-pdf-32-chars!!")
    app = criar_app()
    app.config["TESTING"] = True
    return app, db_path


def _login(client, tipo, credencial, senha):
    resp = client.post(
        "/api/v1/auth/login",
        json={"tipo": tipo, "credencial": credencial, "senha": senha},
    )
    assert resp.status_code == 200, resp.get_json()
    return {"Authorization": f"Bearer {resp.get_json()['access_token']}"}


def test_mtr_corporativo_cdf_e_relatorio_pnrs_pdf(tmp_path, monkeypatch):
    app, db_path = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, "cidadao", "12345678909", "cidadao123")
    h_emp = _login(client, "empresa", "11222333000181", "empresa123")

    # Localiza uma solicitação finalizada da empresa seedada e garante plano pro
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    emp_row = conn.execute(
        "SELECT id_usuario AS id FROM empresa WHERE cnpj = '11222333000181'"
    ).fetchone()
    cid_row = conn.execute(
        "SELECT id_usuario AS id FROM cidadao WHERE cpf = '12345678909'"
    ).fetchone()
    assert emp_row and cid_row
    conn.execute(
        "UPDATE empresa SET plano = 'professional' WHERE id_usuario = ?",
        (emp_row["id"],),
    )
    sol_final = conn.execute(
        """
        SELECT s.id FROM solicitacao_descarte s
        LEFT JOIN ponto_coleta p ON p.id = s.id_ponto_coleta
        WHERE s.id_usuario = ?
          AND UPPER(s.estado) IN ('RECICLADO', 'REUTILIZADO', 'DESCARTADO')
          AND (s.empresa_responsavel_id = ? OR p.id_empresa = ?)
        LIMIT 1
        """,
        (cid_row["id"], emp_row["id"], emp_row["id"]),
    ).fetchone()
    sol_aberta = conn.execute(
        """
        SELECT id FROM solicitacao_descarte
        WHERE id_usuario = ? AND UPPER(estado) NOT IN ('RECICLADO', 'REUTILIZADO', 'DESCARTADO')
        LIMIT 1
        """,
        (cid_row["id"],),
    ).fetchone()
    assert sol_final is not None
    conn.commit()
    conn.close()

    # 1. MTR redesenhado (rascunho com marca d'agua -> pronto + SINIR)
    resp_mtr = client.get(
        f"/api/v1/operacoes/{sol_final['id']}/mtr", headers=h_emp
    )
    assert resp_mtr.status_code == 200, resp_mtr.get_data(as_text=True)
    assert resp_mtr.mimetype == "application/pdf"
    assert resp_mtr.data.startswith(b"%PDF")
    assert len(resp_mtr.data) > 4000

    # 2. CDF para Cidadão e Empresa em solicitação finalizada
    resp_cdf_cid = client.get(
        f"/api/v1/solicitacoes/{sol_final['id']}/cdf", headers=h_cid
    )
    assert resp_cdf_cid.status_code == 200, resp_cdf_cid.get_data(as_text=True)
    assert resp_cdf_cid.mimetype == "application/pdf"
    assert resp_cdf_cid.data.startswith(b"%PDF")
    assert len(resp_cdf_cid.data) > 4000

    resp_cdf_emp = client.get(
        f"/api/v1/solicitacoes/{sol_final['id']}/cdf", headers=h_emp
    )
    assert resp_cdf_emp.status_code == 200
    assert resp_cdf_emp.data.startswith(b"%PDF")

    # CDF bloqueado antes da finalização
    if sol_aberta is not None:
        resp_cdf_block = client.get(
            f"/api/v1/solicitacoes/{sol_aberta['id']}/cdf", headers=h_cid
        )
        assert resp_cdf_block.status_code == 400

    # 3. Relatório PNRS Consolidado em PDF (Empresa Professional OK; Cidadão 403)
    hoje = date.today()
    inicio = (hoje - timedelta(days=365)).isoformat()
    fim = (hoje + timedelta(days=1)).isoformat()
    resp_rel = client.get(
        f"/api/v1/relatorios/pdf?inicio={inicio}&fim={fim}", headers=h_emp
    )
    assert resp_rel.status_code == 200, resp_rel.get_data(as_text=True)
    assert resp_rel.mimetype == "application/pdf"
    assert resp_rel.data.startswith(b"%PDF")
    assert len(resp_rel.data) > 4000

    resp_rel_cid = client.get("/api/v1/relatorios/pdf", headers=h_cid)
    assert resp_rel_cid.status_code == 403
