"""Migration v026: raio específico de coleta domiciliar na base operacional."""


def aplicar(conn) -> None:
    colunas = {
        row['name'] for row in conn.execute("PRAGMA table_info(base_operacional)")
    }
    if 'raio_coleta_domiciliar_km' not in colunas:
        conn.execute(
            "ALTER TABLE base_operacional ADD COLUMN raio_coleta_domiciliar_km REAL"
        )
    conn.execute("""
        UPDATE base_operacional
        SET raio_coleta_domiciliar_km = raio_atendimento_km
        WHERE realiza_coleta_domiciliar = 1
          AND raio_coleta_domiciliar_km IS NULL
    """)
