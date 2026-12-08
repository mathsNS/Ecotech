"""Migration v027: tabelas de gamificação (ledger EcoPoints, check-in diário e resgates)."""


def aplicar(conn) -> None:
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS gamificacao_movimento (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            tipo TEXT NOT NULL,
            referencia_id TEXT NOT NULL,
            pontos_delta INTEGER NOT NULL,
            descricao TEXT NOT NULL,
            criado_em TEXT NOT NULL,
            UNIQUE(usuario_id, tipo, referencia_id)
        )
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_gamificacao_mov_usuario
        ON gamificacao_movimento (usuario_id, criado_em DESC)
        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS gamificacao_checkin (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            data_ref TEXT NOT NULL,
            streak_dia INTEGER NOT NULL,
            pontos_ganhos INTEGER NOT NULL,
            criado_em TEXT NOT NULL,
            UNIQUE(usuario_id, data_ref)
        )
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_gamificacao_checkin_usuario
        ON gamificacao_checkin (usuario_id, data_ref DESC)
        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS gamificacao_resgate (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            recompensa_codigo TEXT NOT NULL,
            recompensa_titulo TEXT NOT NULL,
            categoria TEXT NOT NULL,
            custo_ecopoints INTEGER NOT NULL,
            codigo_voucher TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'ativo',
            criado_em TEXT NOT NULL
        )
        """
    )
    conn.execute(
        """
        CREATE INDEX IF NOT EXISTS idx_gamificacao_resgate_usuario
        ON gamificacao_resgate (usuario_id, criado_em DESC)
        """
    )
