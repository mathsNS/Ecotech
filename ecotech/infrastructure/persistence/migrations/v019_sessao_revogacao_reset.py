"""Migration 19: token_version, refresh_token (30d) e reset_senha_token (regra 0.6)."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    if not _coluna_existe(conn, "usuario", "token_version"):
        conn.execute(
            "ALTER TABLE usuario ADD COLUMN token_version INTEGER NOT NULL DEFAULT 1"
        )

    conn.execute("""
        CREATE TABLE IF NOT EXISTS refresh_token (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            token_hash TEXT NOT NULL UNIQUE,
            expira_em TEXT NOT NULL,
            criado_em TEXT NOT NULL,
            revogado_em TEXT,
            substituido_por TEXT,
            FOREIGN KEY(usuario_id) REFERENCES usuario(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_refresh_token_usuario "
        "ON refresh_token(usuario_id, revogado_em)"
    )

    conn.execute("""
        CREATE TABLE IF NOT EXISTS reset_senha_token (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            token_hash TEXT NOT NULL UNIQUE,
            expira_em TEXT NOT NULL,
            criado_em TEXT NOT NULL,
            usado_em TEXT,
            FOREIGN KEY(usuario_id) REFERENCES usuario(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_reset_senha_usuario "
        "ON reset_senha_token(usuario_id, usado_em)"
    )
