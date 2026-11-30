"""Migration 17: historico imutavel de pesagem e acordo/contestacao do cidadao."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    colunas = (
        ("status_peso", "TEXT NOT NULL DEFAULT 'estimado'"),
        ("peso_prazo_aprovacao_em", "TEXT"),
        ("peso_contestacao_motivo", "TEXT"),
        ("peso_contestado_em", "TEXT"),
        ("peso_resolvido_por", "TEXT"),
        ("peso_resolvido_em", "TEXT"),
        ("peso_resolucao_justificativa", "TEXT"),
    )
    for nome, definicao in colunas:
        if not _coluna_existe(conn, "solicitacao_descarte", nome):
            conn.execute(
                f"ALTER TABLE solicitacao_descarte ADD COLUMN {nome} {definicao}"
            )

    conn.execute("""
        CREATE TABLE IF NOT EXISTS pesagem_historico (
            id TEXT PRIMARY KEY,
            solicitacao_id TEXT NOT NULL,
            peso_estimado_kg REAL NOT NULL,
            peso_aferido_kg REAL NOT NULL CHECK(peso_aferido_kg > 0),
            diferenca_kg REAL NOT NULL,
            diferenca_percentual REAL NOT NULL,
            divergencia_relevante INTEGER NOT NULL DEFAULT 0,
            justificativa TEXT NOT NULL DEFAULT '',
            foto_id TEXT,
            autor_id TEXT NOT NULL,
            autor_tipo TEXT NOT NULL,
            origem TEXT NOT NULL DEFAULT 'afericao_empresa'
                CHECK(origem IN ('afericao_empresa', 'resolucao_admin')),
            criado_em TEXT NOT NULL,
            FOREIGN KEY(solicitacao_id) REFERENCES solicitacao_descarte(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_pesagem_historico_sol "
        "ON pesagem_historico(solicitacao_id, criado_em)"
    )
