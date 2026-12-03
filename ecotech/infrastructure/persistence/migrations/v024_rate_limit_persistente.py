"""Migration v024: persistência de tentativas de rate limit em SQLite."""


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS tentativa_rate_limit (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            chave TEXT NOT NULL,
            criado_em TEXT NOT NULL
        )
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_tentativa_rate_limit_chave_data
        ON tentativa_rate_limit (chave, criado_em)
    """)
