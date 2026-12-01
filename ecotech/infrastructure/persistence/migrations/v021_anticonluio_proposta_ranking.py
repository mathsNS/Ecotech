"""Migration 21: piso universal por classe, taxa fixa anticonluio, proposta pre-contato e detector de subfaturamento."""

from datetime import datetime, timezone


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS piso_classe_preco (
            classe TEXT PRIMARY KEY,
            nome TEXT NOT NULL,
            piso_centavos_por_kg INTEGER NOT NULL CHECK(piso_centavos_por_kg >= 0),
            taxa_fixa_ecotech_centavos INTEGER NOT NULL CHECK(taxa_fixa_ecotech_centavos >= 0),
            atualizado_em TEXT NOT NULL
        )
    """)

    agora = datetime.now(timezone.utc).isoformat(timespec="seconds")
    padroes = (
        ("telefonia", "Telefonia e Celulares", 2500, 800, agora),
        ("informatica", "Informática e Notebooks", 1500, 1000, agora),
        ("tvs_monitores", "TVs e Monitores", 600, 1200, agora),
        ("linha_branca", "Linha Branca", 350, 1800, agora),
        ("eletroportateis", "Eletroportáteis e Outros", 500, 800, agora),
    )
    conn.executemany("""
        INSERT OR IGNORE INTO piso_classe_preco
            (classe, nome, piso_centavos_por_kg, taxa_fixa_ecotech_centavos, atualizado_em)
        VALUES (?, ?, ?, ?, ?)
    """, padroes)

    if not _coluna_existe(conn, "empresa", "penalidade_ranking"):
        conn.execute(
            "ALTER TABLE empresa ADD COLUMN penalidade_ranking REAL NOT NULL DEFAULT 0.0"
        )

    for col, defn in (
        ("valor_proposto_centavos", "INTEGER"),
        ("piso_minimo_centavos", "INTEGER"),
        ("taxa_fixa_centavos", "INTEGER"),
        ("proposta_enviada_em", "TEXT"),
    ):
        if not _coluna_existe(conn, "oferta_coleta", col):
            conn.execute(f"ALTER TABLE oferta_coleta ADD COLUMN {col} {defn}")

    for col, defn in (
        ("classe_preco", "TEXT"),
        ("valor_proposta_aceita_centavos", "INTEGER"),
        ("piso_snapshot_centavos", "INTEGER"),
        ("taxa_fixa_snapshot_centavos", "INTEGER"),
        ("proposta_aceita_em", "TEXT"),
        ("alerta_subfaturamento", "INTEGER NOT NULL DEFAULT 0"),
        ("motivo_subfaturamento", "TEXT"),
    ):
        if not _coluna_existe(conn, "solicitacao_descarte", col):
            conn.execute(f"ALTER TABLE solicitacao_descarte ADD COLUMN {col} {defn}")

    conn.execute("""
        CREATE TABLE IF NOT EXISTS alerta_subfaturamento (
            id TEXT PRIMARY KEY,
            solicitacao_id TEXT NOT NULL,
            empresa_id TEXT NOT NULL,
            classe TEXT NOT NULL,
            valor_proposto_centavos INTEGER NOT NULL,
            valor_final_centavos INTEGER NOT NULL,
            mediana_classe_centavos INTEGER NOT NULL,
            motivo TEXT NOT NULL,
            resolvido INTEGER NOT NULL DEFAULT 0,
            criado_em TEXT NOT NULL,
            FOREIGN KEY(solicitacao_id) REFERENCES solicitacao_descarte(id),
            FOREIGN KEY(empresa_id) REFERENCES usuario(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_alerta_subfat_resolvido "
        "ON alerta_subfaturamento(resolvido, criado_em)"
    )
