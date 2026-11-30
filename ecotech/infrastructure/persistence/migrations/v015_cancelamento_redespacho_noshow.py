"""Migration 15: cancelamento, desistencia com redespacho e registro de no-show."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    colunas = (
        ("motivo_cancelamento", "TEXT"),
        ("cancelado_por", "TEXT"),
        ("cancelado_em", "TEXT"),
        ("redespachos_count", "INTEGER NOT NULL DEFAULT 0"),
        ("empresas_desistentes_json", "TEXT NOT NULL DEFAULT '[]'"),
        ("noshow_count", "INTEGER NOT NULL DEFAULT 0"),
        ("ultimo_noshow_em", "TEXT"),
        ("ultimo_noshow_motivo", "TEXT"),
        ("ultimo_noshow_por", "TEXT"),
    )
    for nome, definicao in colunas:
        if not _coluna_existe(conn, "solicitacao_descarte", nome):
            conn.execute(
                f"ALTER TABLE solicitacao_descarte ADD COLUMN {nome} {definicao}"
            )

    conn.execute("""
        CREATE TABLE IF NOT EXISTS solicitacao_ocorrencia (
            id TEXT PRIMARY KEY,
            solicitacao_id TEXT NOT NULL,
            tipo TEXT NOT NULL CHECK(tipo IN (
                'CANCELAMENTO_CIDADAO',
                'CANCELAMENTO_ADMIN',
                'DESISTENCIA_EMPRESA',
                'REDESPACHO_AUTO',
                'REDESPACHO_ESGOTADO',
                'NO_SHOW'
            )),
            autor_id TEXT NOT NULL,
            autor_tipo TEXT NOT NULL,
            motivo TEXT NOT NULL DEFAULT '',
            detalhes_json TEXT NOT NULL DEFAULT '{}',
            criado_em TEXT NOT NULL,
            FOREIGN KEY(solicitacao_id) REFERENCES solicitacao_descarte(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_ocorrencia_solicitacao "
        "ON solicitacao_ocorrencia(solicitacao_id, criado_em)"
    )
