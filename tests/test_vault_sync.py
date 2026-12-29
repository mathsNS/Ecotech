"""Testes da persistencia SQLite e storage de midias via Cloudflare KV Vault."""

import gzip
import io
import sqlite3
from urllib.error import HTTPError

from ecotech.infrastructure.storage import ArmazenamentoVaultHttp, criar_armazenamento_padrao
from ecotech.infrastructure.vault_sync import SincronizadorVaultSQLite


class _RespFake:
    def __init__(self, status: int, body: bytes = b""):
        self.status = status
        self._body = body

    def read(self) -> bytes:
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


def _criar_opener_memoria(store: dict[str, bytes]):
    def opener(req, timeout=10):
        url = req.full_url
        method = req.get_method()
        assert req.headers.get("X-vault-secret") == "segredo-vault-teste"
        if method == "PUT":
            store[url] = req.data or b""
            return _RespFake(200, b'{"ok":true}')
        if method == "GET":
            if url not in store:
                raise HTTPError(url, 404, "Not Found", {}, io.BytesIO(b"Not found"))
            return _RespFake(200, store[url])
        if method == "DELETE":
            store.pop(url, None)
            return _RespFake(200, b'{"ok":true}')
        raise AssertionError(f"Metodo inesperado: {method}")

    return opener


def test_armazenamento_vault_http_crud_e_factory(monkeypatch):
    store: dict[str, bytes] = {}
    st = ArmazenamentoVaultHttp(
        vault_url="https://vault.test",
        vault_secret="segredo-vault-teste",
        opener=_criar_opener_memoria(store),
    )
    chave = st.salvar("solicitacoes/s1/foto.png", b"\x89PNGteste", "image/png")
    assert chave == "solicitacoes/s1/foto.png"
    assert st.obter(chave) == b"\x89PNGteste"
    assert st.remover(chave) is True
    assert st.obter(chave) is None

    monkeypatch.setenv("ECOTECH_STORAGE_PROVIDER", "vault")
    monkeypatch.setenv("ECOTECH_VAULT_URL", "https://vault.test")
    monkeypatch.setenv("ECOTECH_VAULT_SECRET", "segredo-vault-teste")
    criado = criar_armazenamento_padrao()
    assert isinstance(criado, ArmazenamentoVaultHttp)
    assert criado.provedor == "vault"


def test_vault_sync_envia_snapshot_online_e_restaura_em_disco_limpo(tmp_path):
    store: dict[str, bytes] = {}
    opener = _criar_opener_memoria(store)

    db_origem = tmp_path / "origem.db"
    con = sqlite3.connect(str(db_origem))
    con.execute("PRAGMA journal_mode = WAL")
    con.execute("CREATE TABLE teste_persistencia (id INTEGER PRIMARY KEY, nome TEXT)")
    con.execute("INSERT INTO teste_persistencia (nome) VALUES ('EcoTech 24/7')")
    con.commit()
    con.close()

    sync1 = SincronizadorVaultSQLite(
        vault_url="https://vault.test",
        vault_secret="segredo-vault-teste",
        habilitado=True,
        debounce_segundos=0,
        opener=opener,
    )
    assert sync1.configurado is True
    assert sync1.sincronizar_agora(str(db_origem)) is True
    assert "https://vault.test/vault/db" in store
    # Confirma que o payload enviado e um gzip valido de SQLite
    raw = gzip.decompress(store["https://vault.test/vault/db"])
    assert raw.startswith(b"SQLite format 3\x00")

    # Simula novo container Render com disco limpo
    db_destino = tmp_path / "container_novo" / "ecotech.db"
    sync2 = SincronizadorVaultSQLite(
        vault_url="https://vault.test",
        vault_secret="segredo-vault-teste",
        habilitado=True,
        debounce_segundos=0,
        opener=opener,
    )
    assert sync2.restaurar_se_disponivel(str(db_destino)) is True
    assert sync2.restaurado_no_boot is True

    con2 = sqlite3.connect(str(db_destino))
    rows = con2.execute("SELECT nome FROM teste_persistencia").fetchall()
    con2.close()
    assert rows == [("EcoTech 24/7",)]
