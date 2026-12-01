"""Migration v022: cadastro operacional da empresa, MTR formal e protocolo SINIR."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS empresa_cadastro_operacional (
            empresa_id TEXT PRIMARY KEY,
            responsavel_tecnico TEXT NOT NULL DEFAULT '',
            cargo_responsavel TEXT NOT NULL DEFAULT '',
            telefone_operacional TEXT NOT NULL DEFAULT '',
            licenca_ambiental_numero TEXT NOT NULL DEFAULT '',
            licenca_ambiental_validade TEXT,
            frota_json TEXT NOT NULL DEFAULT '[]',
            motoristas_json TEXT NOT NULL DEFAULT '[]',
            destinador_nome TEXT NOT NULL DEFAULT '',
            destinador_cnpj TEXT NOT NULL DEFAULT '',
            destinador_licenca TEXT NOT NULL DEFAULT '',
            homologado_admin INTEGER NOT NULL DEFAULT 0,
            atualizado_em TEXT NOT NULL,
            FOREIGN KEY (empresa_id) REFERENCES empresa(id_usuario)
        )
    """)

    for coluna, definicao in (
        ("mtr_status", "TEXT NOT NULL DEFAULT 'pendente'"),
        ("mtr_protocolo_sinir", "TEXT"),
        ("concluida_em", "TEXT"),
    ):
        if not _coluna_existe(conn, "solicitacao_descarte", coluna):
            conn.execute(
                f"ALTER TABLE solicitacao_descarte ADD COLUMN {coluna} {definicao}"
            )
