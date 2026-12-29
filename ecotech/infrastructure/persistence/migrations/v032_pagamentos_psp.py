"""Migration 32: cria tabelas de assinaturas B2B, idempotencia de webhooks e colunas PSP em saque."""


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS assinatura_empresa (
            id TEXT PRIMARY KEY,
            empresa_id TEXT NOT NULL,
            plano_id TEXT NOT NULL,
            provedor TEXT NOT NULL DEFAULT 'asaas',
            psp_customer_id TEXT,
            psp_subscription_id TEXT UNIQUE,
            psp_payment_id TEXT,
            invoice_url TEXT,
            pix_copia_cola TEXT,
            status TEXT NOT NULL DEFAULT 'pendente',
            valor_mensal_centavos INTEGER NOT NULL DEFAULT 0,
            criada_em TEXT NOT NULL,
            atualizada_em TEXT NOT NULL,
            FOREIGN KEY (empresa_id) REFERENCES usuario(id) ON DELETE CASCADE
        )
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_assinatura_empresa_atual
        ON assinatura_empresa(empresa_id, atualizada_em DESC)
    """)
    conn.execute("""
        CREATE TABLE IF NOT EXISTS pagamento_webhook_evento (
            evento_id TEXT PRIMARY KEY,
            provedor TEXT NOT NULL,
            tipo_evento TEXT NOT NULL,
            referencia_externa TEXT,
            payload_json TEXT NOT NULL,
            processado_em TEXT NOT NULL
        )
    """)
    colunas_saque = {
        row[1] for row in conn.execute("PRAGMA table_info(saque)")
    }
    if "psp_provider" not in colunas_saque:
        conn.execute("ALTER TABLE saque ADD COLUMN psp_provider TEXT")
    if "psp_transfer_id" not in colunas_saque:
        conn.execute("ALTER TABLE saque ADD COLUMN psp_transfer_id TEXT")
    if "psp_status" not in colunas_saque:
        conn.execute("ALTER TABLE saque ADD COLUMN psp_status TEXT")
