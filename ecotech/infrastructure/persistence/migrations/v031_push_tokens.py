"""Migration 31: cria tabela de tokens de dispositivos para Push Notifications (FCM HTTP v1)."""


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS dispositivo_push_token (
            id TEXT PRIMARY KEY,
            usuario_id TEXT NOT NULL,
            token TEXT NOT NULL UNIQUE,
            plataforma TEXT NOT NULL CHECK (plataforma IN ('android', 'ios', 'web')),
            ativo INTEGER NOT NULL DEFAULT 1,
            criado_em TEXT NOT NULL,
            atualizado_em TEXT NOT NULL,
            FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
        )
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_push_token_usuario_ativo
        ON dispositivo_push_token(usuario_id, ativo)
    """)
