"""Migration v023: colunas de consentimento versionado LGPD e anonimização de conta."""


def _coluna_existe(conn, tabela: str, coluna: str) -> bool:
    return any(
        row[1] == coluna for row in conn.execute(f"PRAGMA table_info({tabela})")
    )


def aplicar(conn) -> None:
    for coluna, definicao in (
        ("termo_versao", "TEXT"),
        ("termo_aceito_em", "TEXT"),
        ("privacidade_versao", "TEXT"),
        ("privacidade_aceita_em", "TEXT"),
        ("anonimizado_em", "TEXT"),
    ):
        if not _coluna_existe(conn, "usuario", coluna):
            conn.execute(f"ALTER TABLE usuario ADD COLUMN {coluna} {definicao}")
