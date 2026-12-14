"""Guarda alterações dos pontos do cadastro que antes não tinham data."""


def aplicar(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS historico_pontos_base (
            id INTEGER PRIMARY KEY,
            usuario_id TEXT NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
            pontos INTEGER NOT NULL,
            criado_em TEXT NOT NULL,
            saldo_anterior INTEGER NOT NULL DEFAULT 0
        )
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_pontos_base_usuario
        ON historico_pontos_base(usuario_id, criado_em)
    """)
    # O instante da migração não é uma data de conquista.
    conn.execute("""
        INSERT INTO historico_pontos_base(usuario_id, pontos, criado_em, saldo_anterior)
        SELECT c.id_usuario, c.pontos, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'), 1
        FROM cidadao c JOIN usuario u ON u.id = c.id_usuario
        WHERE c.pontos > 0 AND u.anonimizado_em IS NULL
          AND NOT EXISTS (SELECT 1 FROM historico_pontos_base h WHERE h.usuario_id = c.id_usuario)
    """)
    conn.execute("""
        CREATE TRIGGER IF NOT EXISTS registrar_pontos_iniciais
        AFTER INSERT ON cidadao WHEN NEW.pontos > 0
        BEGIN
            INSERT INTO historico_pontos_base(usuario_id, pontos, criado_em)
            VALUES (NEW.id_usuario, NEW.pontos, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        END
    """)
    conn.execute("""
        CREATE TRIGGER IF NOT EXISTS registrar_variacao_pontos
        AFTER UPDATE OF pontos ON cidadao
        WHEN COALESCE(NEW.pontos, 0) != COALESCE(OLD.pontos, 0)
        BEGIN
            INSERT INTO historico_pontos_base(usuario_id, pontos, criado_em)
            VALUES (NEW.id_usuario, COALESCE(NEW.pontos, 0), strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        END
    """)
