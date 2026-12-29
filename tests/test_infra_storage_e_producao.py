"""Testes da fundacao de producao: ECOTECH_DB_PATH, storage R2/S3/local, backup e /excluir-conta."""

from __future__ import annotations

import gzip
from pathlib import Path
import sqlite3

import pytest

from ecotech.infrastructure.persistence.dados import Dados
from ecotech.infrastructure.storage import (
    ArmazenamentoLocal,
    ArmazenamentoS3SigV4,
    criar_armazenamento_padrao,
)
from ecotech.infrastructure.web import criar_app

RAIZ = Path(__file__).resolve().parent.parent


class _RespFake:
    def __init__(self, status: int = 200, body: bytes = b"") -> None:
        self.status = status
        self._body = body

    def read(self) -> bytes:
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False


def test_dados_respeita_ecotech_db_path_e_cria_diretorio(tmp_path, monkeypatch):
    destino = tmp_path / "volume" / "sub" / "prod.db"
    monkeypatch.setenv("ECOTECH_DB_PATH", str(destino))
    monkeypatch.setenv("ECOTECH_STORAGE_PROVIDER", "sqlite")

    dados = Dados()
    try:
        assert destino.is_file()
        assert dados.buscar_versao_schema() >= 30
    finally:
        dados.conn.close()


def test_armazenamento_local_protege_contra_path_traversal(tmp_path):
    st = ArmazenamentoLocal(tmp_path / "midia")
    chave = st.salvar("fotos/sol1/f1.jpg", b"abc123", "image/jpeg")
    assert st.obter(chave) == b"abc123"
    assert st.remover(chave) is True
    assert st.obter(chave) is None

    with pytest.raises(ValueError):
        st.salvar("../fora.txt", b"x")
    assert st.obter("../../fora.txt") is None


def test_armazenamento_s3_sigv4_assina_put_get_delete_compativel_r2():
    chamadas = []

    def fake_opener(req, timeout=15):
        chamadas.append({
            "method": req.get_method(),
            "url": req.full_url,
            "headers": dict(req.header_items()),
            "data": req.data,
        })
        if req.get_method() == "GET":
            return _RespFake(200, b"bytes-r2")
        return _RespFake(200, b"")

    st = ArmazenamentoS3SigV4(
        endpoint="https://conta123.r2.cloudflarestorage.com",
        bucket="ecotech-prod",
        access_key_id="AKIA_TESTE",
        secret_access_key="SEGREDO_R2_TESTE",
        region="auto",
        http_opener=fake_opener,
    )

    chave = st.salvar("fotos/sol-1/f1.jpg", b"img-bytes", "image/jpeg")
    assert chave == "fotos/sol-1/f1.jpg"
    assert st.obter(chave) == b"bytes-r2"
    assert st.remover(chave) is True

    assert [c["method"] for c in chamadas] == ["PUT", "GET", "DELETE"]
    for c in chamadas:
        auth = c["headers"].get("Authorization", "")
        assert auth.startswith("AWS4-HMAC-SHA256 Credential=AKIA_TESTE/")
        assert "/auto/s3/aws4_request" in auth
        assert c["url"] == "https://conta123.r2.cloudflarestorage.com/ecotech-prod/fotos/sol-1/f1.jpg"


def test_foto_no_storage_externo_nao_infla_blob_sqlite_e_mantem_leitura(tmp_path, monkeypatch):
    db_path = tmp_path / "storage.db"
    monkeypatch.setenv("ECOTECH_DB_PATH", str(db_path))
    monkeypatch.setenv("ECOTECH_STORAGE_PROVIDER", "local")
    monkeypatch.setenv("ECOTECH_STORAGE_LOCAL_DIR", str(tmp_path / "uploads"))

    dados = Dados()
    try:
        assert dados.storage.provedor == "local"
        dados.conn.execute(
            "INSERT INTO usuario (id, nome, email, tipo, ativo) VALUES ('u1', 'Ana', 'a@a.com', 'cidadao', 1)"
        )
        dados.conn.execute(
            "INSERT INTO solicitacao_descarte (id, id_usuario, estado, data_criacao) VALUES ('s1', 'u1', 'SOLICITADO', '2026-12-29 10:00')"
        )
        dados.conn.commit()

        dados.salvar_foto_solicitacao("f1", "s1", "item.jpg", "image/jpeg", b"JPEGDATA_EXTERNO", "2026-12-29T10:00:00")
        raw = dados.conn.execute("SELECT conteudo, storage_key, storage_provider FROM solicitacao_foto WHERE id = 'f1'").fetchone()
        assert raw["conteudo"] == b""
        assert raw["storage_key"] == "fotos/s1/f1/item.jpg"
        assert raw["storage_provider"] == "local"

        recuperada = dados.buscar_foto_solicitacao("f1")
        assert recuperada is not None
        assert recuperada["conteudo"] == b"JPEGDATA_EXTERNO"
    finally:
        dados.conn.close()


def test_pagina_publica_excluir_conta_health_e_cli_backup(tmp_path, monkeypatch):
    db_path = tmp_path / "prod_cli.db"
    monkeypatch.setenv("ECOTECH_DB_PATH", str(db_path))
    monkeypatch.setenv("ECOTECH_STORAGE_PROVIDER", "local")
    monkeypatch.setenv("ECOTECH_STORAGE_LOCAL_DIR", str(tmp_path / "r2_simulado"))
    monkeypatch.setenv("ECOTECH_SEED_DEMO", "false")
    monkeypatch.setenv("ECOTECH_JWT_SECRET", "segredo-jwt-prod-32-caracteres-ok!!")

    app = criar_app()
    app.config["TESTING"] = True
    client = app.test_client()

    resp_exc = client.get("/excluir-conta")
    assert resp_exc.status_code == 200
    html = resp_exc.get_data(as_text=True)
    assert "Exclusão de Conta" in html
    assert "LGPD" in html
    assert "MTR" in html

    resp_h = client.get("/health")
    assert resp_h.status_code == 200
    hj = resp_h.get_json()
    assert hj["status"] == "ok"
    assert hj["storage"] == "local"
    assert hj["schema_version"] >= 30

    runner = app.test_cli_runner()
    backup_dir = tmp_path / "bkp"
    res = runner.invoke(args=["backup-banco", "--destino", str(backup_dir), "--reter", "2"])
    assert res.exit_code == 0, res.output
    assert "remoto=True" in res.output
    arquivos = list(backup_dir.glob("ecotech-*.db.gz"))
    assert len(arquivos) == 1
    with gzip.open(arquivos[0], "rb") as gz:
        assert gz.read(16).startswith(b"SQLite format 3")
    # Verifica copia enviada para o storage externo (r2_simulado/backups/...)
    assert (tmp_path / "r2_simulado" / "backups" / arquivos[0].name).is_file()


def test_arquivos_infra_producao_e_cloudflare_pages_presentes():
    assert (RAIZ / "compose.prod.yml").is_file()
    assert (RAIZ / "Caddyfile").is_file()
    assert (RAIZ / "mobile" / "web" / "_redirects").is_file()
    assert (RAIZ / "mobile" / "scripts" / "build-web-cloudflare.ps1").is_file()
    prod = (RAIZ / "compose.prod.yml").read_text(encoding="utf-8")
    assert "caddy:" in prod
    assert "backup-banco" in prod
    assert "ECOTECH_DB_PATH: /data/ecotech.db" in prod
    assert 'ECOTECH_SEED_DEMO: "false"' in prod
    assert criar_armazenamento_padrao().provedor in ("sqlite", "local", "r2", "s3")
