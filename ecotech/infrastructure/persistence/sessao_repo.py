"""Mixin SQLite para refresh tokens (30d), revogação real e recuperação de senha (regra 0.6)."""

from __future__ import annotations

import hashlib
import re
import secrets
import uuid
from datetime import datetime, timedelta, timezone


class SessaoSegurancaRepoMixin:
    """Persistência de refresh tokens com rotação, token_version e reset de senha."""

    REFRESH_TOKEN_DIAS = 30
    RESET_SENHA_MINUTOS = 15

    @staticmethod
    def _hash_token_opaco(raw_token: str) -> str:
        return hashlib.sha256(str(raw_token).encode('utf-8')).hexdigest()

    def obter_token_version(self, usuario_id: str) -> int:
        row = self.conn.execute(
            "SELECT token_version FROM usuario WHERE id = ?",
            (usuario_id,),
        ).fetchone()
        if not row:
            return 0
        return int(row['token_version'] or 1)

    def revogar_sessoes_usuario(
        self, usuario_id: str, agora: str | None = None
    ) -> int:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        with self.conn:
            self.conn.execute("""
                UPDATE usuario
                SET token_version = COALESCE(token_version, 1) + 1
                WHERE id = ?
            """, (usuario_id,))
            self.conn.execute("""
                UPDATE refresh_token
                SET revogado_em = COALESCE(revogado_em, ?)
                WHERE usuario_id = ? AND revogado_em IS NULL
            """, (agora_iso, usuario_id))
        return self.obter_token_version(usuario_id)

    def criar_refresh_token(
        self,
        usuario_id: str,
        dias_validade: int | None = None,
        agora: str | None = None,
    ) -> dict:
        dias = dias_validade or self.REFRESH_TOKEN_DIAS
        agora_dt = (
            datetime.fromisoformat(agora) if agora else datetime.now()
        ).replace(microsecond=0)
        agora_iso = agora_dt.isoformat(timespec='seconds')
        expira_iso = (agora_dt + timedelta(days=dias)).isoformat(timespec='seconds')
        raw = secrets.token_urlsafe(48)
        token_hash = self._hash_token_opaco(raw)
        token_id = str(uuid.uuid4())
        with self.conn:
            self.conn.execute("""
                INSERT INTO refresh_token
                    (id, usuario_id, token_hash, expira_em, criado_em)
                VALUES (?, ?, ?, ?, ?)
            """, (token_id, usuario_id, token_hash, expira_iso, agora_iso))
        return {
            'id': token_id,
            'refresh_token': raw,
            'expira_em': expira_iso,
        }

    def rotacionar_refresh_token(
        self,
        raw_token: str,
        dias_validade: int | None = None,
        agora: str | None = None,
    ) -> dict:
        if not raw_token or not str(raw_token).strip():
            raise PermissionError('Refresh token ausente ou inválido.')
        dias = dias_validade or self.REFRESH_TOKEN_DIAS
        agora_dt = (
            datetime.fromisoformat(agora) if agora else datetime.now()
        ).replace(microsecond=0)
        agora_iso = agora_dt.isoformat(timespec='seconds')
        expira_iso = (agora_dt + timedelta(days=dias)).isoformat(timespec='seconds')
        token_hash = self._hash_token_opaco(str(raw_token).strip())

        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            row = self.conn.execute("""
                SELECT rt.*, u.nome, u.tipo, u.ativo, u.token_version
                FROM refresh_token rt
                JOIN usuario u ON u.id = rt.usuario_id
                WHERE rt.token_hash = ?
            """, (token_hash,)).fetchone()
            if not row:
                raise PermissionError('Refresh token inválido.')
            if not row['ativo']:
                raise PermissionError('Usuário inativo.')
            if row['revogado_em'] is not None:
                # Reuso de refresh token ja revogado -> revoga todas as sessoes do usuario
                self.conn.execute("""
                    UPDATE usuario
                    SET token_version = COALESCE(token_version, 1) + 1
                    WHERE id = ?
                """, (row['usuario_id'],))
                self.conn.execute("""
                    UPDATE refresh_token
                    SET revogado_em = COALESCE(revogado_em, ?)
                    WHERE usuario_id = ? AND revogado_em IS NULL
                """, (agora_iso, row['usuario_id']))
                self.conn.commit()
                raise PermissionError('Refresh token revogado; faça login novamente.')
            if str(row['expira_em']) <= agora_iso:
                self.conn.execute(
                    "UPDATE refresh_token SET revogado_em = ? WHERE id = ?",
                    (agora_iso, row['id']),
                )
                self.conn.commit()
                raise PermissionError('Refresh token expirado; faça login novamente.')

            novo_raw = secrets.token_urlsafe(48)
            novo_hash = self._hash_token_opaco(novo_raw)
            novo_id = str(uuid.uuid4())
            self.conn.execute("""
                INSERT INTO refresh_token
                    (id, usuario_id, token_hash, expira_em, criado_em)
                VALUES (?, ?, ?, ?, ?)
            """, (novo_id, row['usuario_id'], novo_hash, expira_iso, agora_iso))
            self.conn.execute("""
                UPDATE refresh_token
                SET revogado_em = ?, substituido_por = ?
                WHERE id = ?
            """, (agora_iso, novo_id, row['id']))
            self.conn.commit()
            return {
                'usuario_id': row['usuario_id'],
                'nome': row['nome'],
                'tipo': row['tipo'],
                'token_version': int(row['token_version'] or 1),
                'refresh_token': novo_raw,
                'expira_em': expira_iso,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def revogar_refresh_token(
        self, raw_token: str, agora: str | None = None
    ) -> bool:
        if not raw_token:
            return False
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        token_hash = self._hash_token_opaco(str(raw_token).strip())
        with self.conn:
            cur = self.conn.execute("""
                UPDATE refresh_token
                SET revogado_em = COALESCE(revogado_em, ?)
                WHERE token_hash = ?
            """, (agora_iso, token_hash))
        return cur.rowcount == 1

    def criar_token_reset_senha(
        self,
        email: str,
        validade_minutos: int | None = None,
        agora: str | None = None,
    ) -> dict | None:
        email_norm = str(email or '').strip().lower()
        if not email_norm:
            return None
        with self.transacao_imediata():
            row = self.conn.execute(
                "SELECT id, nome, email FROM usuario WHERE LOWER(email) = ? AND ativo = 1",
                (email_norm,),
            ).fetchone()
            if not row:
                return None
            minutos = validade_minutos or self.RESET_SENHA_MINUTOS
            agora_dt = (
                datetime.fromisoformat(agora) if agora else datetime.now()
            ).replace(microsecond=0)
            agora_iso = agora_dt.isoformat(timespec='seconds')
            expira_iso = (agora_dt + timedelta(minutes=minutos)).isoformat(timespec='seconds')
            raw = f"{secrets.randbelow(1_000_000):06d}"
            token_hash = self._hash_token_opaco(raw)
            for _ in range(5):
                colisao = self.conn.execute(
                    "SELECT 1 FROM reset_senha_token WHERE token_hash = ? LIMIT 1",
                    (token_hash,),
                ).fetchone()
                if not colisao:
                    break
                raw = f"{secrets.randbelow(1_000_000):06d}"
                token_hash = self._hash_token_opaco(raw)
            # Invalida resets anteriores pendentes do mesmo usuario
            self.conn.execute("""
                UPDATE reset_senha_token
                SET usado_em = ?
                WHERE usuario_id = ? AND usado_em IS NULL
            """, (agora_iso, row['id']))
            self.conn.execute("""
                INSERT INTO reset_senha_token
                    (id, usuario_id, token_hash, expira_em, criado_em)
                VALUES (?, ?, ?, ?, ?)
            """, (str(uuid.uuid4()), row['id'], token_hash, expira_iso, agora_iso))
        return {
            'usuario_id': row['id'],
            'nome': row['nome'],
            'email': row['email'],
            'token': raw,
            'expira_em': expira_iso,
        }

    def consumir_token_reset_senha(
        self,
        raw_token: str,
        novo_password_hash: str,
        agora: str | None = None,
    ) -> str:
        codigo_limpo = re.sub(r'[\s-]+', '', str(raw_token or ''))
        if not codigo_limpo:
            raise ValueError('Informe o código de recuperação de senha.')
        agora_dt = (
            datetime.fromisoformat(agora) if agora else datetime.now()
        ).replace(microsecond=0)
        agora_iso = agora_dt.isoformat(timespec='seconds')
        token_hash = self._hash_token_opaco(codigo_limpo)

        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            row = self.conn.execute("""
                SELECT rt.*, u.ativo
                FROM reset_senha_token rt
                JOIN usuario u ON u.id = rt.usuario_id
                WHERE rt.token_hash = ?
            """, (token_hash,)).fetchone()
            if not row or not row['ativo']:
                raise ValueError('Código de recuperação inválido.')
            if row['usado_em'] is not None:
                raise ValueError('Este código de recuperação já foi utilizado.')
            if str(row['expira_em']) < agora_iso:
                raise ValueError('Código de recuperação expirado. Solicite um novo.')

            self.conn.execute("""
                UPDATE reset_senha_token SET usado_em = ? WHERE id = ?
            """, (agora_iso, row['id']))
            self.conn.execute("""
                UPDATE usuario
                SET password_hash = ?,
                    token_version = COALESCE(token_version, 1) + 1
                WHERE id = ?
            """, (novo_password_hash, row['usuario_id']))
            self.conn.execute("""
                UPDATE refresh_token
                SET revogado_em = COALESCE(revogado_em, ?)
                WHERE usuario_id = ? AND revogado_em IS NULL
            """, (agora_iso, row['usuario_id']))
            self.conn.commit()
            return row['usuario_id']
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def consumir_tentativa_rate_limit(
        self,
        chave: str,
        limite: int,
        janela_segundos: int,
        agora: datetime | None = None,
    ) -> bool:
        agora_dt = agora or datetime.now(timezone.utc)
        corte_iso = (agora_dt - timedelta(seconds=janela_segundos)).isoformat()
        chave = self._hash_token_opaco(chave)
        with self.transacao_imediata():
            self.conn.execute(
                "DELETE FROM tentativa_rate_limit WHERE chave = ? AND criado_em <= ?",
                (chave, corte_iso),
            )
            total = self.conn.execute(
                "SELECT COUNT(*) FROM tentativa_rate_limit WHERE chave = ?", (chave,)
            ).fetchone()[0]
            if total >= limite:
                return False
            self.conn.execute(
                "INSERT INTO tentativa_rate_limit (chave, criado_em) VALUES (?, ?)",
                (chave, agora_dt.isoformat()),
            )
            return True

    def limpar_tentativas_rate_limit(self, chave: str) -> None:
        with self.conn:
            self.conn.execute(
                "DELETE FROM tentativa_rate_limit WHERE chave = ?",
                (self._hash_token_opaco(chave),),
            )
