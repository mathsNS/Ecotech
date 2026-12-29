"""Persistencia de tokens de dispositivos para Push Notifications (FCM)."""

from __future__ import annotations

from datetime import datetime, timezone
import uuid


PLATAFORMAS_PUSH_VALIDAS = frozenset({'android', 'ios', 'web'})


class PushTokenRepoMixin:
    """Gerencia tokens FCM ativos por usuario e limpeza de tokens invalidos."""

    def registrar_push_token(
        self,
        usuario_id: str,
        token: str,
        plataforma: str = 'android',
    ) -> dict:
        token_limpo = str(token or '').strip()
        if len(token_limpo) < 12 or len(token_limpo) > 512:
            raise ValueError('Token de dispositivo invalido.')
        plat = str(plataforma or 'android').strip().lower()
        if plat not in PLATAFORMAS_PUSH_VALIDAS:
            raise ValueError('Plataforma invalida. Use android, ios ou web.')
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            existente = self.conn.execute(
                "SELECT id FROM dispositivo_push_token WHERE token = ?",
                (token_limpo,),
            ).fetchone()
            if existente:
                token_id = existente['id']
                self.conn.execute(
                    """
                    UPDATE dispositivo_push_token
                    SET usuario_id = ?, plataforma = ?, ativo = 1, atualizado_em = ?
                    WHERE id = ?
                    """,
                    (usuario_id, plat, agora, token_id),
                )
            else:
                token_id = str(uuid.uuid4())
                self.conn.execute(
                    """
                    INSERT INTO dispositivo_push_token
                        (id, usuario_id, token, plataforma, ativo, criado_em, atualizado_em)
                    VALUES (?, ?, ?, ?, 1, ?, ?)
                    """,
                    (token_id, usuario_id, token_limpo, plat, agora, agora),
                )
        return {
            'id': token_id,
            'usuario_id': usuario_id,
            'plataforma': plat,
            'ativo': True,
            'atualizado_em': agora,
        }

    def desativar_push_token(self, usuario_id: str, token: str) -> bool:
        token_limpo = str(token or '').strip()
        if not token_limpo:
            return False
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            cur = self.conn.execute(
                """
                UPDATE dispositivo_push_token
                SET ativo = 0, atualizado_em = ?
                WHERE usuario_id = ? AND token = ?
                """,
                (agora, usuario_id, token_limpo),
            )
            return cur.rowcount > 0

    def desativar_push_token_global(self, token: str) -> bool:
        token_limpo = str(token or '').strip()
        if not token_limpo:
            return False
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            cur = self.conn.execute(
                """
                UPDATE dispositivo_push_token
                SET ativo = 0, atualizado_em = ?
                WHERE token = ?
                """,
                (agora, token_limpo),
            )
            return cur.rowcount > 0

    def listar_push_tokens_ativos(self, usuario_id: str) -> list[dict]:
        rows = self.conn.execute(
            """
            SELECT id, token, plataforma, atualizado_em
            FROM dispositivo_push_token
            WHERE usuario_id = ? AND ativo = 1
            ORDER BY atualizado_em DESC
            """,
            (usuario_id,),
        ).fetchall()
        return [dict(r) for r in rows]
