"""Migration v028: tabela de doações para causas socioambientais e suporte a DOACAO_CAUSA no ledger."""


def aplicar(conn) -> None:
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS doacao_causa (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            causa_codigo TEXT NOT NULL,
            causa_titulo TEXT NOT NULL,
            valor_centavos INTEGER NOT NULL,
            ecopoints_bonus INTEGER NOT NULL DEFAULT 0,
            origem TEXT NOT NULL DEFAULT 'carteira',
            saque_id TEXT,
            id_cliente TEXT,
            status TEXT NOT NULL DEFAULT 'confirmada',
            repassada_em TEXT,
            repassada_por TEXT,
            criado_em TEXT NOT NULL,
            UNIQUE(usuario_id, id_cliente)
        )
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_doacao_causa_usuario
        ON doacao_causa (usuario_id, criado_em DESC)
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_doacao_causa_status
        ON doacao_causa (status, causa_codigo)
        """
    )

    # Atualiza CHECK constraint de lancamento_financeiro para aceitar DOACAO_CAUSA
    row_sql = conn.execute(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'lancamento_financeiro'"
    ).fetchone()
    ddl = str(row_sql[0] if row_sql else '')
    if ddl and 'DOACAO_CAUSA' not in ddl:
        conn.execute(
            """
            CREATE TABLE lancamento_financeiro_v28 (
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
                    'AJUSTE_OVERRIDE',
                    'DOACAO_CAUSA'
                )),
                valor_centavos INTEGER NOT NULL,
                status TEXT NOT NULL CHECK(status IN (
                    'pendente', 'disponivel', 'reservado', 'liquidado', 'estornado'
                )),
                descricao TEXT NOT NULL DEFAULT '',
                criado_em TEXT NOT NULL,
                FOREIGN KEY(usuario_id) REFERENCES usuario(id)
            )
            """
        )
        conn.execute(
            """
            INSERT INTO lancamento_financeiro_v28 (
                id, usuario_id, solicitacao_id, saque_id, tipo,
                valor_centavos, status, descricao, criado_em
            )
            SELECT id, usuario_id, solicitacao_id, saque_id, tipo,
                   valor_centavos, status, descricao, criado_em
            FROM lancamento_financeiro
            """
        )
        conn.execute("DROP TABLE lancamento_financeiro")
        conn.execute("ALTER TABLE lancamento_financeiro_v28 RENAME TO lancamento_financeiro")
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_ledger_fin_usuario "
            "ON lancamento_financeiro(usuario_id, criado_em)"
        )
        conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_ledger_fin_solicitacao "
            "ON lancamento_financeiro(solicitacao_id)"
        )
