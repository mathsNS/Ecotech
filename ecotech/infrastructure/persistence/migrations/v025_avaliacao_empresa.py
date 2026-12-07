"""Migration v025: avaliação do serviço da empresa pelo cidadão."""


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS avaliacao_empresa (
            id TEXT PRIMARY KEY,
            solicitacao_id TEXT NOT NULL UNIQUE,
            cidadao_id TEXT NOT NULL,
            empresa_id TEXT NOT NULL,
            tipo_coleta TEXT NOT NULL DEFAULT 'domiciliar',
            nota INTEGER NOT NULL CHECK (nota >= 1 AND nota <= 5),
            criterios_json TEXT NOT NULL DEFAULT '{}',
            comentario TEXT NOT NULL DEFAULT '',
            criado_em TEXT NOT NULL,
            FOREIGN KEY (solicitacao_id) REFERENCES solicitacao_descarte(id),
            FOREIGN KEY (cidadao_id) REFERENCES usuario(id),
            FOREIGN KEY (empresa_id) REFERENCES usuario(id)
        )
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_avaliacao_empresa_empresa
        ON avaliacao_empresa (empresa_id, criado_em DESC)
    """)
