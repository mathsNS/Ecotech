"""Migration v033: opcao de destaque na busca/mapa para pontos de coleta por plano."""


def aplicar(conn) -> None:
    colunas = {
        row[1] for row in conn.execute("PRAGMA table_info(ponto_coleta)")
    }
    if "destaque_busca" not in colunas:
        conn.execute(
            "ALTER TABLE ponto_coleta "
            "ADD COLUMN destaque_busca INTEGER NOT NULL DEFAULT 1"
        )
