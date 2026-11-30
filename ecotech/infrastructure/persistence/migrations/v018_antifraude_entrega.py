"""Migration 18: token QR/codigo de contingencia e foto obrigatoria na entrega (regra 0.2)."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    colunas = (
        ("entrega_token_qr", "TEXT"),
        ("entrega_codigo_contingencia", "TEXT"),
        ("entrega_token_gerado_em", "TEXT"),
        ("entrega_token_usado_em", "TEXT"),
        ("foto_entrega_id", "TEXT"),
        ("entrega_confirmada_em", "TEXT"),
        ("entrega_confirmada_por", "TEXT"),
    )
    for nome, definicao in colunas:
        if not _coluna_existe(conn, "solicitacao_descarte", nome):
            conn.execute(
                f"ALTER TABLE solicitacao_descarte ADD COLUMN {nome} {definicao}"
            )
