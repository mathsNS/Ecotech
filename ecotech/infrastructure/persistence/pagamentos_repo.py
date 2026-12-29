"""Persistencia de assinaturas B2B, transferencias Pix PSP e webhooks idempotentes."""

from __future__ import annotations

from datetime import datetime, timezone
import json
import uuid


class PagamentosPspRepoMixin:
    """Gerencia estado de assinaturas, webhooks idempotentes e vinculo PSP de saques."""

    def buscar_psp_customer_empresa(self, empresa_id: str, provedor: str = 'asaas') -> str | None:
        row = self.conn.execute(
            """
            SELECT psp_customer_id
            FROM assinatura_empresa
            WHERE empresa_id = ? AND provedor = ? AND psp_customer_id IS NOT NULL AND psp_customer_id != ''
            ORDER BY atualizada_em DESC
            LIMIT 1
            """,
            (empresa_id, provedor),
        ).fetchone()
        return str(row['psp_customer_id']) if row else None

    def registrar_assinatura_checkout(
        self,
        *,
        empresa_id: str,
        plano_id: str,
        valor_mensal_centavos: int,
        provedor: str = 'asaas',
        psp_customer_id: str | None = None,
        psp_subscription_id: str | None = None,
        psp_payment_id: str | None = None,
        invoice_url: str | None = None,
        pix_copia_cola: str | None = None,
        status: str = 'pendente',
    ) -> dict:
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        assinatura_id = str(uuid.uuid4())
        with self.transacao_imediata():
            self.conn.execute(
                """
                INSERT INTO assinatura_empresa (
                    id, empresa_id, plano_id, provedor, psp_customer_id,
                    psp_subscription_id, psp_payment_id, invoice_url,
                    pix_copia_cola, status, valor_mensal_centavos,
                    criada_em, atualizada_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    assinatura_id, empresa_id, plano_id, provedor, psp_customer_id,
                    psp_subscription_id, psp_payment_id, invoice_url,
                    pix_copia_cola, status, int(valor_mensal_centavos),
                    agora, agora,
                ),
            )
        return self.buscar_assinatura_atual_empresa(empresa_id)

    def buscar_assinatura_atual_empresa(self, empresa_id: str) -> dict | None:
        row = self.conn.execute(
            """
            SELECT id, empresa_id, plano_id, provedor, psp_customer_id,
                   psp_subscription_id, psp_payment_id, invoice_url,
                   pix_copia_cola, status, valor_mensal_centavos,
                   criada_em, atualizada_em
            FROM assinatura_empresa
            WHERE empresa_id = ?
            ORDER BY atualizada_em DESC, criada_em DESC
            LIMIT 1
            """,
            (empresa_id,),
        ).fetchone()
        if not row:
            return None
        d = dict(row)
        d['valor_mensal'] = round(int(d.get('valor_mensal_centavos') or 0) / 100.0, 2)
        return d

    def atualizar_assinatura_por_webhook(
        self,
        *,
        psp_subscription_id: str | None = None,
        psp_payment_id: str | None = None,
        empresa_id: str | None = None,
        novo_status: str,
        ativar_plano: bool = False,
        rebaixar_para_free: bool = False,
    ) -> dict | None:
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            row = None
            if psp_subscription_id:
                row = self.conn.execute(
                    "SELECT * FROM assinatura_empresa WHERE psp_subscription_id = ?",
                    (psp_subscription_id,),
                ).fetchone()
            if row is None and psp_payment_id:
                row = self.conn.execute(
                    "SELECT * FROM assinatura_empresa WHERE psp_payment_id = ?",
                    (psp_payment_id,),
                ).fetchone()
            if row is None and empresa_id:
                row = self.conn.execute(
                    """
                    SELECT * FROM assinatura_empresa
                    WHERE empresa_id = ?
                    ORDER BY atualizada_em DESC LIMIT 1
                    """,
                    (empresa_id,),
                ).fetchone()
            if row is None:
                return None

            self.conn.execute(
                """
                UPDATE assinatura_empresa
                SET status = ?, psp_payment_id = COALESCE(?, psp_payment_id), atualizada_em = ?
                WHERE id = ?
                """,
                (novo_status, psp_payment_id, agora, row['id']),
            )
            if ativar_plano:
                self.conn.execute(
                    "UPDATE empresa SET plano = ? WHERE id_usuario = ?",
                    (row['plano_id'], row['empresa_id']),
                )
            elif rebaixar_para_free:
                self.conn.execute(
                    "UPDATE empresa SET plano = 'free' WHERE id_usuario = ?",
                    (row['empresa_id'],),
                )
        return self.buscar_assinatura_atual_empresa(row['empresa_id'])

    def vincular_transferencia_pix_saque(
        self,
        saque_id: str,
        *,
        provedor: str,
        psp_transfer_id: str,
        psp_status: str,
    ) -> None:
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            self.conn.execute(
                """
                UPDATE saque
                SET psp_provider = ?, psp_transfer_id = ?, psp_status = ?, atualizado_em = ?
                WHERE id = ?
                """,
                (provedor, psp_transfer_id, psp_status, agora, saque_id),
            )

    def buscar_saque_por_psp_transfer(self, psp_transfer_id: str) -> dict | None:
        row = self.conn.execute(
            "SELECT * FROM saque WHERE psp_transfer_id = ? LIMIT 1",
            (psp_transfer_id,),
        ).fetchone()
        return dict(row) if row else None

    def buscar_saque_por_id(self, saque_id: str) -> dict | None:
        row = self.conn.execute(
            "SELECT * FROM saque WHERE id = ? LIMIT 1",
            (saque_id,),
        ).fetchone()
        return dict(row) if row else None

    def registrar_webhook_idempotente(
        self,
        *,
        evento_id: str,
        provedor: str,
        tipo_evento: str,
        referencia_externa: str | None,
        payload: dict,
    ) -> bool:
        """Retorna True se o evento for novo e False se ja tiver sido processado."""
        chave = str(evento_id or '').strip()
        if not chave:
            raise ValueError('Identificador do evento de webhook ausente.')
        agora = datetime.now(timezone.utc).isoformat(timespec='seconds')
        with self.transacao_imediata():
            ja = self.conn.execute(
                "SELECT 1 FROM pagamento_webhook_evento WHERE evento_id = ?",
                (chave,),
            ).fetchone()
            if ja:
                return False
            self.conn.execute(
                """
                INSERT INTO pagamento_webhook_evento
                    (evento_id, provedor, tipo_evento, referencia_externa, payload_json, processado_em)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    chave,
                    provedor,
                    tipo_evento,
                    referencia_externa,
                    json.dumps(payload, ensure_ascii=False),
                    agora,
                ),
            )
            return True
