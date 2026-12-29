"""Adaptador de armazenamento de objetos (Cloudflare R2 / S3, disco local ou SQLite).

Usa apenas a biblioteca padrao do Python (AWS Signature Version 4 sobre HTTPS),
evitando dependencias pesadas na imagem Docker e mantendo fallback transparente
para SQLite em desenvolvimento e testes.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
from datetime import datetime, timezone
import hashlib
import hmac
import logging
import os
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlparse
from urllib.request import Request, urlopen

logger = logging.getLogger(__name__)


class ArmazenamentoObjetos(ABC):
    """Contrato minimo para persistencia de midias e backups fora do SQLite."""

    provedor: str = "sqlite"

    @property
    def externo(self) -> bool:
        return self.provedor != "sqlite"

    @abstractmethod
    def salvar(self, chave: str, conteudo: bytes, mime_type: str = "application/octet-stream") -> str:
        """Grava um objeto e retorna a chave persistida."""

    @abstractmethod
    def obter(self, chave: str) -> bytes | None:
        """Recupera os bytes do objeto ou None se nao encontrado."""

    @abstractmethod
    def remover(self, chave: str) -> bool:
        """Remove o objeto se existir."""


class ArmazenamentoSQLite(ArmazenamentoObjetos):
    """Modo padrao sem storage externo: os bytes permanecem no proprio SQLite."""

    provedor = "sqlite"

    def salvar(self, chave: str, conteudo: bytes, mime_type: str = "application/octet-stream") -> str:
        return ""

    def obter(self, chave: str) -> bytes | None:
        return None

    def remover(self, chave: str) -> bool:
        return False


class ArmazenamentoLocal(ArmazenamentoObjetos):
    """Armazena objetos em um diretorio local persistente com protecao de path."""

    provedor = "local"

    def __init__(self, diretorio_base: str | Path) -> None:
        self._base = Path(diretorio_base).resolve()
        self._base.mkdir(parents=True, exist_ok=True)

    def _caminho_seguro(self, chave: str) -> Path:
        limpa = str(chave or "").strip().lstrip("/").replace("\\", "/")
        if not limpa or ".." in Path(limpa).parts:
            raise ValueError("Chave de armazenamento invalida")
        alvo = (self._base / limpa).resolve()
        if self._base != alvo and self._base not in alvo.parents:
            raise ValueError("Chave de armazenamento fora do diretorio permitido")
        return alvo

    def salvar(self, chave: str, conteudo: bytes, mime_type: str = "application/octet-stream") -> str:
        alvo = self._caminho_seguro(chave)
        alvo.parent.mkdir(parents=True, exist_ok=True)
        alvo.write_bytes(conteudo)
        return str(chave).strip().lstrip("/")

    def obter(self, chave: str) -> bytes | None:
        try:
            alvo = self._caminho_seguro(chave)
        except ValueError:
            return None
        if not alvo.is_file():
            return None
        return alvo.read_bytes()

    def remover(self, chave: str) -> bool:
        try:
            alvo = self._caminho_seguro(chave)
        except ValueError:
            return False
        if alvo.is_file():
            alvo.unlink()
            return True
        return False


def _hmac_sha256(chave: bytes, mensagem: str) -> bytes:
    return hmac.new(chave, mensagem.encode("utf-8"), hashlib.sha256).digest()


def _chave_assinatura_v4(secret_key: str, data_stamp: str, regiao: str, servico: str = "s3") -> bytes:
    k_date = _hmac_sha256(f"AWS4{secret_key}".encode("utf-8"), data_stamp)
    k_region = _hmac_sha256(k_date, regiao)
    k_service = _hmac_sha256(k_region, servico)
    return _hmac_sha256(k_service, "aws4_request")


class ArmazenamentoS3SigV4(ArmazenamentoObjetos):
    """Cliente leve S3/Cloudflare R2 com assinatura AWS SigV4 (path-style)."""

    provedor = "r2"

    def __init__(
        self,
        *,
        endpoint: str,
        bucket: str,
        access_key_id: str,
        secret_access_key: str,
        region: str = "auto",
        provedor: str = "r2",
        timeout: int = 15,
        http_opener=None,
    ) -> None:
        self.endpoint = endpoint.strip().rstrip("/")
        self.bucket = bucket.strip().strip("/")
        self.access_key_id = access_key_id.strip()
        self.secret_access_key = secret_access_key.strip()
        self.region = (region or "auto").strip()
        self.provedor = provedor
        self.timeout = timeout
        self._opener = http_opener or urlopen
        if not (self.endpoint and self.bucket and self.access_key_id and self.secret_access_key):
            raise ValueError("Configuracao S3/R2 incompleta")

    def _montar_requisicao_assinada(
        self,
        metodo: str,
        chave: str,
        *,
        payload: bytes = b"",
        mime_type: str | None = None,
        agora: datetime | None = None,
    ) -> Request:
        chave_limpa = str(chave or "").strip().lstrip("/")
        if not chave_limpa:
            raise ValueError("Chave de objeto obrigatoria")
        dt = agora or datetime.now(timezone.utc)
        amz_date = dt.strftime("%Y%m%dT%H%M%SZ")
        date_stamp = dt.strftime("%Y%m%d")

        parsed = urlparse(self.endpoint)
        host = parsed.netloc
        base_path = parsed.path.rstrip("/")
        quoted_key = "/".join(quote(seg, safe="-_.~") for seg in chave_limpa.split("/"))
        canonical_uri = f"{base_path}/{quote(self.bucket, safe='-_.~')}/{quoted_key}"
        url = f"{parsed.scheme}://{host}{canonical_uri}"

        payload_hash = hashlib.sha256(payload).hexdigest()
        headers_assinados = {
            "host": host,
            "x-amz-content-sha256": payload_hash,
            "x-amz-date": amz_date,
        }
        if mime_type:
            headers_assinados["content-type"] = mime_type

        nomes_ordenados = sorted(headers_assinados.keys())
        canonical_headers = "".join(f"{k}:{headers_assinados[k]}\n" for k in nomes_ordenados)
        signed_headers = ";".join(nomes_ordenados)
        canonical_request = "\n".join([
            metodo.upper(),
            canonical_uri,
            "",
            canonical_headers,
            signed_headers,
            payload_hash,
        ])
        scope = f"{date_stamp}/{self.region}/s3/aws4_request"
        string_to_sign = "\n".join([
            "AWS4-HMAC-SHA256",
            amz_date,
            scope,
            hashlib.sha256(canonical_request.encode("utf-8")).hexdigest(),
        ])
        signing_key = _chave_assinatura_v4(self.secret_access_key, date_stamp, self.region, "s3")
        signature = hmac.new(signing_key, string_to_sign.encode("utf-8"), hashlib.sha256).hexdigest()
        authorization = (
            f"AWS4-HMAC-SHA256 Credential={self.access_key_id}/{scope}, "
            f"SignedHeaders={signed_headers}, Signature={signature}"
        )

        req_headers = {
            "Authorization": authorization,
            "x-amz-content-sha256": payload_hash,
            "x-amz-date": amz_date,
        }
        if mime_type:
            req_headers["Content-Type"] = mime_type
        return Request(url, data=payload if metodo.upper() == "PUT" else None, headers=req_headers, method=metodo.upper())

    def salvar(self, chave: str, conteudo: bytes, mime_type: str = "application/octet-stream") -> str:
        req = self._montar_requisicao_assinada("PUT", chave, payload=conteudo, mime_type=mime_type)
        with self._opener(req, timeout=self.timeout) as resp:
            status = getattr(resp, "status", 200)
            if not (200 <= status < 300):
                raise RuntimeError(f"Falha ao enviar objeto para {self.provedor}: HTTP {status}")
        return str(chave).strip().lstrip("/")

    def obter(self, chave: str) -> bytes | None:
        req = self._montar_requisicao_assinada("GET", chave)
        try:
            with self._opener(req, timeout=self.timeout) as resp:
                return resp.read()
        except HTTPError as exc:
            if exc.code == 404:
                return None
            logger.warning("Erro HTTP ao ler objeto %s no %s: %s", chave, self.provedor, exc.code)
            return None
        except (URLError, TimeoutError, OSError) as exc:
            logger.warning("Falha de rede ao ler objeto %s no %s: %s", chave, self.provedor, exc)
            return None

    def remover(self, chave: str) -> bool:
        req = self._montar_requisicao_assinada("DELETE", chave)
        try:
            with self._opener(req, timeout=self.timeout) as resp:
                return 200 <= getattr(resp, "status", 204) < 300
        except (HTTPError, URLError, TimeoutError, OSError) as exc:
            logger.warning("Falha ao remover objeto %s no %s: %s", chave, self.provedor, exc)
            return False


class ArmazenamentoVaultHttp(ArmazenamentoObjetos):
    """Armazena midias no Cloudflare KV via Worker autenticado (1 GB gratis, sem cartao)."""

    provedor = "vault"

    def __init__(
        self,
        *,
        vault_url: str,
        vault_secret: str,
        timeout: int = 20,
        opener=urlopen,
    ) -> None:
        self.vault_url = vault_url.strip().rstrip("/")
        self.vault_secret = vault_secret.strip()
        self.timeout = timeout
        self._opener = opener

    def _url_objeto(self, chave: str) -> str:
        limpa = str(chave or "").strip().lstrip("/").replace("\\", "/")
        if not limpa or ".." in Path(limpa).parts:
            raise ValueError("Chave de armazenamento invalida")
        return f"{self.vault_url}/vault/obj/{quote(limpa, safe='/')}"

    def _headers(self, extra: dict[str, str] | None = None) -> dict[str, str]:
        hdrs = {
            "X-Vault-Secret": self.vault_secret,
            "User-Agent": "EcoTech-Storage/1.0",
        }
        if extra:
            hdrs.update(extra)
        return hdrs

    def salvar(self, chave: str, conteudo: bytes, mime_type: str = "application/octet-stream") -> str:
        limpa = str(chave or "").strip().lstrip("/").replace("\\", "/")
        req = Request(
            self._url_objeto(limpa),
            data=conteudo,
            headers=self._headers({"Content-Type": mime_type or "application/octet-stream"}),
            method="PUT",
        )
        with self._opener(req, timeout=self.timeout) as resp:
            status = getattr(resp, "status", 200)
            if not (200 <= status < 300):
                raise RuntimeError(f"Falha ao salvar objeto no vault (HTTP {status}).")
        return limpa

    def obter(self, chave: str) -> bytes | None:
        try:
            req = Request(self._url_objeto(chave), headers=self._headers(), method="GET")
            with self._opener(req, timeout=self.timeout) as resp:
                return resp.read()
        except HTTPError as exc:
            if exc.code == 404:
                return None
            logger.warning("Erro HTTP ao ler objeto %s no vault: %s", chave, exc.code)
            return None
        except (URLError, TimeoutError, OSError, ValueError) as exc:
            logger.warning("Falha ao ler objeto %s no vault: %s", chave, exc)
            return None

    def remover(self, chave: str) -> bool:
        try:
            req = Request(self._url_objeto(chave), headers=self._headers(), method="DELETE")
            with self._opener(req, timeout=self.timeout) as resp:
                return 200 <= getattr(resp, "status", 200) < 300
        except (HTTPError, URLError, TimeoutError, OSError, ValueError) as exc:
            logger.warning("Falha ao remover objeto %s no vault: %s", chave, exc)
            return False


def criar_armazenamento_padrao() -> ArmazenamentoObjetos:
    """Seleciona automaticamente R2/S3, Cloudflare KV Vault, disco local ou SQLite pelas variaveis de ambiente."""
    provedor = os.environ.get("ECOTECH_STORAGE_PROVIDER", "").strip().lower()
    endpoint = os.environ.get("ECOTECH_R2_ENDPOINT", "").strip() or os.environ.get("ECOTECH_S3_ENDPOINT", "").strip()
    bucket = os.environ.get("ECOTECH_R2_BUCKET", "").strip() or os.environ.get("ECOTECH_S3_BUCKET", "").strip()
    access_key = os.environ.get("ECOTECH_R2_ACCESS_KEY_ID", "").strip() or os.environ.get("ECOTECH_S3_ACCESS_KEY_ID", "").strip()
    secret_key = os.environ.get("ECOTECH_R2_SECRET_ACCESS_KEY", "").strip() or os.environ.get("ECOTECH_S3_SECRET_ACCESS_KEY", "").strip()
    regiao = os.environ.get("ECOTECH_R2_REGION", "").strip() or os.environ.get("ECOTECH_S3_REGION", "auto").strip() or "auto"
    vault_url = os.environ.get("ECOTECH_VAULT_URL", "").strip()
    vault_secret = os.environ.get("ECOTECH_VAULT_SECRET", "").strip()

    if provedor in ("r2", "s3") or (not provedor and endpoint and bucket and access_key and secret_key):
        return ArmazenamentoS3SigV4(
            endpoint=endpoint,
            bucket=bucket,
            access_key_id=access_key,
            secret_access_key=secret_key,
            region=regiao,
            provedor="s3" if provedor == "s3" else "r2",
        )

    if provedor == "vault" and vault_url and vault_secret:
        return ArmazenamentoVaultHttp(vault_url=vault_url, vault_secret=vault_secret)

    if provedor == "local":
        diretorio = os.environ.get("ECOTECH_STORAGE_LOCAL_DIR", "/data/uploads").strip() or "/data/uploads"
        return ArmazenamentoLocal(diretorio)

    return ArmazenamentoSQLite()
