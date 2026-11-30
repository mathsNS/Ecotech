"""Migration 20: ledger financeiro em centavos, ledger de EcoPoints e ciclo completo de saques Pix."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS lancamento_financeiro (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            solicitacao_id TEXT,
            saque_id TEXT,
            tipo TEXT NOT NULL CHECK(tipo IN (
                'CREDITO_PENDENTE',
                'LIBERACAO_REPASSE',
                'RESERVA_SAQUE',
                'SAQUE_PAGO',
                'ESTORNO_SAQUE',
                'AJUSTE_OVERRIDE'
            )),
            valor_centavos INTEGER NOT NULL,
            status TEXT NOT NULL CHECK(status IN (
                'pendente', 'disponivel', 'reservado', 'liquidado', 'estornado'
            )),
            descricao TEXT NOT NULL DEFAULT '',
            criado_em TEXT NOT NULL,
            FOREIGN KEY(usuario_id) REFERENCES usuario(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_ledger_fin_usuario "
        "ON lancamento_financeiro(usuario_id, criado_em)"
    )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_ledger_fin_solicitacao "
        "ON lancamento_financeiro(solicitacao_id)"
    )

    conn.execute("""
        CREATE TABLE IF NOT EXISTS transacao_pontos (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            solicitacao_id TEXT,
            pontos INTEGER NOT NULL,
            motivo TEXT NOT NULL DEFAULT '',
            criado_em TEXT NOT NULL,
            FOREIGN KEY(usuario_id) REFERENCES usuario(id)
        )
    """)
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_transacao_pontos_usuario "
        "ON transacao_pontos(usuario_id, criado_em)"
    )

    colunas_saque = (
        ("chave_pix", "TEXT NOT NULL DEFAULT ''"),
        ("valor_centavos", "INTEGER NOT NULL DEFAULT 0"),
        ("comprovante_protocolo", "TEXT"),
        ("motivo_rejeicao", "TEXT"),
        ("atualizado_em", "TEXT"),
        ("atualizado_por", "TEXT"),
    )
    for nome, definicao in colunas_saque:
        if not _coluna_existe(conn, "saque", nome):
            conn.execute(f"ALTER TABLE saque ADD COLUMN {nome} {definicao}")
