"""Migration 16: adiciona horario de funcionamento e categorias aceitas em ponto_coleta."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    if not _coluna_existe(conn, "ponto_coleta", "horario_funcionamento_json"):
        conn.execute(
            "ALTER TABLE ponto_coleta "
            "ADD COLUMN horario_funcionamento_json TEXT NOT NULL DEFAULT ''"
        )
    if not _coluna_existe(conn, "ponto_coleta", "categorias_aceitas_json"):
        conn.execute(
            "ALTER TABLE ponto_coleta "
            "ADD COLUMN categorias_aceitas_json TEXT NOT NULL DEFAULT '[\"*\"]'"
        )
