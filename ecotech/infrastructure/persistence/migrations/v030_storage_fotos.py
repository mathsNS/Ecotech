"""Migration 30: suporta referencia externa de fotos (Cloudflare R2 / S3 / disco)."""


def aplicar(conn) -> None:
    colunas = {
        row[1] for row in conn.execute("PRAGMA table_info(solicitacao_foto)")
    }
    if "storage_key" not in colunas:
        conn.execute(
            "ALTER TABLE solicitacao_foto ADD COLUMN storage_key TEXT"
        )
    if "storage_provider" not in colunas:
        conn.execute(
            "ALTER TABLE solicitacao_foto ADD COLUMN storage_provider TEXT DEFAULT 'sqlite'"
        )
