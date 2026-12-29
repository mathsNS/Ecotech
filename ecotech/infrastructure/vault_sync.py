"""Sincronizacao automatica de snapshot SQLite com Cloudflare KV Vault (zero cartao).

Projetado para hospedagens de container gratuito com disco efemero (ex.: Render Free):
- No boot: restaura o snapshot gzip mais recente de ECOTECH_VAULT_URL antes de abrir o SQLite.
- Apos escritas HTTP: executa sqlite3.Connection.backup() online -> gzip -> PUT /vault/db
  com debounce curto (1.5s) e flush sincrono no encerramento do processo (atexit).
- So ativa quando ECOTECH_VAULT_SYNC=true + ECOTECH_VAULT_URL + ECOTECH_VAULT_SECRET
  estao definidos (nunca interfere em desenvolvimento local ou pytest).
"""

from __future__ import annotations

import atexit
import gzip
import logging
import os
from pathlib import Path
import sqlite3
import tempfile
import threading
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

logger = logging.getLogger(__name__)

SQLITE_HEADER = b"SQLite format 3\x00"


class SincronizadorVaultSQLite:
    """Sincroniza um arquivo SQLite local com o Cloudflare KV Vault via HTTPS."""

    def __init__(
        self,
        *,
        vault_url: str | None = None,
        vault_secret: str | None = None,
        habilitado: bool | None = None,
        debounce_segundos: float = 1.5,
        timeout: int = 25,
        opener=urlopen,
    ) -> None:
        env = os.environ.get("ECOTECH_ENV", "development").strip().lower()
        self.vault_url = (
            vault_url if vault_url is not None else os.environ.get("ECOTECH_VAULT_URL", "")
        ).strip().rstrip("/")
        self.vault_secret = (
            vault_secret
            if vault_secret is not None
            else os.environ.get("ECOTECH_VAULT_SECRET", "")
        ).strip()
        if habilitado is None:
            flag = os.environ.get("ECOTECH_VAULT_SYNC", "").strip().lower()
            habilitado = flag in ("1", "true", "sim", "yes")
        self._habilitado = bool(habilitado) and env != "testing"
        self.debounce_segundos = max(0.0, float(debounce_segundos))
        self.timeout = timeout
        self._opener = opener
        self._lock = threading.Lock()
        self._timer: threading.Timer | None = None
        self._ultimo_db_path: str | None = None
        self._pendente = False
        self._restaurado_no_boot = False
        self._atexit_registrado = False

    @property
    def configurado(self) -> bool:
        return self._habilitado and bool(self.vault_url and self.vault_secret)

    @property
    def restaurado_no_boot(self) -> bool:
        return self._restaurado_no_boot

    def _headers(self, extra: dict[str, str] | None = None) -> dict[str, str]:
        hdrs = {
            "X-Vault-Secret": self.vault_secret,
            "User-Agent": "EcoTech-VaultSync/1.0",
        }
        if extra:
            hdrs.update(extra)
        return hdrs

    def restaurar_se_disponivel(self, db_path: str) -> bool:
        """Baixa o snapshot mais recente do Vault antes do SQLite ser aberto."""
        if not self.configurado or not db_path or db_path == ":memory:":
            return False
        self._ultimo_db_path = db_path
        self._registrar_atexit()

        req = Request(
            f"{self.vault_url}/vault/db",
            headers=self._headers(),
            method="GET",
        )
        try:
            with self._opener(req, timeout=self.timeout) as resp:
                gz_bytes = resp.read()
        except HTTPError as exc:
            if exc.code == 404:
                logger.info("Vault vazio no primeiro boot; novo banco sera criado e enviado.")
                return False
            logger.warning("Falha HTTP %s ao restaurar banco do Vault.", exc.code)
            return False
        except (URLError, TimeoutError, OSError) as exc:
            logger.warning("Falha de rede ao restaurar banco do Vault: %s", exc)
            return False

        try:
            raw = gzip.decompress(gz_bytes)
        except OSError as exc:
            logger.error("Snapshot gzip do Vault corrompido: %s", exc)
            return False
        if not raw.startswith(SQLITE_HEADER):
            logger.error("Snapshot do Vault nao possui cabecalho SQLite valido.")
            return False

        alvo = Path(db_path)
        alvo.parent.mkdir(parents=True, exist_ok=True)
        tmp = alvo.with_suffix(alvo.suffix + ".restore.tmp")
        tmp.write_bytes(raw)
        for sufixo in ("-wal", "-shm"):
            arq_aux = Path(f"{db_path}{sufixo}")
            if arq_aux.exists():
                arq_aux.unlink(missing_ok=True)
        os.replace(tmp, alvo)
        self._restaurado_no_boot = True
        logger.info(
            "Banco SQLite restaurado do Cloudflare Vault (%d KB raw, %d KB gzip).",
            len(raw) // 1024,
            len(gz_bytes) // 1024,
        )
        return True

    def _gerar_snapshot_gzip(self, db_path: str) -> bytes:
        with tempfile.NamedTemporaryFile(suffix=".db", delete=False) as tf:
            tmp_path = tf.name
        try:
            src = sqlite3.connect(db_path, timeout=10)
            dst = sqlite3.connect(tmp_path)
            try:
                src.backup(dst)
                dst.commit()
            finally:
                dst.close()
                src.close()
            raw = Path(tmp_path).read_bytes()
            return gzip.compress(raw, compresslevel=6)
        finally:
            Path(tmp_path).unlink(missing_ok=True)

    def sincronizar_agora(self, db_path: str | None = None) -> bool:
        """Gera backup consistente online do SQLite e envia ao Vault imediatamente."""
        caminho = db_path or self._ultimo_db_path
        if not self.configurado or not caminho or caminho == ":memory:":
            return False
        if not Path(caminho).is_file():
            return False
        self._ultimo_db_path = caminho
        self._registrar_atexit()

        with self._lock:
            if self._timer is not None:
                self._timer.cancel()
                self._timer = None
            self._pendente = False
            try:
                gz_bytes = self._gerar_snapshot_gzip(caminho)
                req = Request(
                    f"{self.vault_url}/vault/db",
                    data=gz_bytes,
                    headers=self._headers({"Content-Type": "application/gzip"}),
                    method="PUT",
                )
                with self._opener(req, timeout=self.timeout) as resp:
                    status = getattr(resp, "status", 200)
                    if 200 <= status < 300:
                        logger.info("Snapshot SQLite enviado ao Vault (%d KB gzip).", len(gz_bytes) // 1024)
                        return True
                    logger.warning("Vault retornou HTTP %s ao salvar snapshot.", status)
                    return False
            except Exception as exc:  # pragma: no cover - degradacao segura de rede
                logger.warning("Falha ao sincronizar snapshot SQLite com o Vault: %s", exc)
                return False

    def agendar_sincronizacao(self, db_path: str) -> None:
        """Agenda sincronizacao com coalesce para evitar excesso de escritas no KV."""
        if not self.configurado or not db_path or db_path == ":memory:":
            return
        self._ultimo_db_path = db_path
        self._registrar_atexit()

        if self.debounce_segundos <= 0:
            self.sincronizar_agora(db_path)
            return

        with self._lock:
            self._pendente = True
            if self._timer is not None:
                self._timer.cancel()
            timer = threading.Timer(self.debounce_segundos, self.sincronizar_agora, args=(db_path,))
            timer.daemon = True
            self._timer = timer
            timer.start()

    def _flush_encerramento(self) -> None:
        if self._pendente and self._ultimo_db_path:
            self.sincronizar_agora(self._ultimo_db_path)

    def _registrar_atexit(self) -> None:
        if not self._atexit_registrado:
            self._atexit_registrado = True
            atexit.register(self._flush_encerramento)
