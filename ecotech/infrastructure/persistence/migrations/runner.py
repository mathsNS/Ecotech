"""Executor pequeno e transacional de migrations SQLite."""

from datetime import datetime, timezone

from .v001_integridade_basica import aplicar as aplicar_v001
from .v002_idempotencia_financeira import aplicar as aplicar_v002
from .v003_bases_localizacao import aplicar as aplicar_v003
from .v004_elegibilidade_ranking import aplicar as aplicar_v004
from .v005_ofertas_despacho import aplicar as aplicar_v005
from .v006_aceite_atribuicao import aplicar as aplicar_v006
from .v007_agendamento import aplicar as aplicar_v007
from .v008_chat import aplicar as aplicar_v008
from .v009_observabilidade import aplicar as aplicar_v009
from .v010_notificacoes_lidas import aplicar as aplicar_v010
from .v011_fotos_solicitacao import aplicar as aplicar_v011
from .v012_peso_aferido import aplicar as aplicar_v012
from .v013_ano_dispositivo import aplicar as aplicar_v013
from .v014_saque_titular import aplicar as aplicar_v014
from .v015_cancelamento_redespacho_noshow import aplicar as aplicar_v015
from .v016_horarios_ponto_coleta import aplicar as aplicar_v016
from .v017_auditoria_peso import aplicar as aplicar_v017
from .v018_antifraude_entrega import aplicar as aplicar_v018
from .v019_sessao_revogacao_reset import aplicar as aplicar_v019
from .v020_ledger_financeiro_saques import aplicar as aplicar_v020
from .v021_anticonluio_proposta_ranking import aplicar as aplicar_v021
from .v022_cadastro_operacional_mtr import aplicar as aplicar_v022
from .v023_lgpd_consentimento_anonimizacao import aplicar as aplicar_v023
from .v024_rate_limit_persistente import aplicar as aplicar_v024
from .v025_avaliacao_empresa import aplicar as aplicar_v025
from .v026_raio_coleta_domiciliar import aplicar as aplicar_v026
from .v027_gamificacao import aplicar as aplicar_v027
from .v028_doacoes import aplicar as aplicar_v028
from .v029_historico_pontos_base import aplicar as aplicar_v029
from .v030_storage_fotos import aplicar as aplicar_v030
from .v031_push_tokens import aplicar as aplicar_v031
from .v032_pagamentos_psp import aplicar as aplicar_v032
from .v033_destaque_pontos_mapa import aplicar as aplicar_v033


MIGRATIONS = (
    (1, "integridade_basica", aplicar_v001),
    (2, "idempotencia_financeira", aplicar_v002),
    (3, "bases_operacionais_localizacao", aplicar_v003),
    (4, "elegibilidade_ranking", aplicar_v004),
    (5, "ofertas_despacho_progressivo", aplicar_v005),
    (6, "aceite_atribuição_atomica", aplicar_v006),
    (7, "negociacao_agendamento", aplicar_v007),
    (8, "chat_solicitacao", aplicar_v008),
    (9, "eventos_operacionais", aplicar_v009),
    (10, "leitura_notificacoes", aplicar_v010),
    (11, "fotos_solicitacao", aplicar_v011),
    (12, "peso_aferido", aplicar_v012),
    (13, "ano_dispositivo", aplicar_v013),
    (14, "saque_titular", aplicar_v014),
    (15, "cancelamento_redespacho_noshow", aplicar_v015),
    (16, "horarios_ponto_coleta", aplicar_v016),
    (17, "auditoria_peso", aplicar_v017),
    (18, "antifraude_entrega", aplicar_v018),
    (19, "sessao_revogacao_reset", aplicar_v019),
    (20, "ledger_financeiro_saques", aplicar_v020),
    (21, "anticonluio_proposta_ranking", aplicar_v021),
    (22, "cadastro_operacional_mtr", aplicar_v022),
    (23, "lgpd_consentimento_anonimizacao", aplicar_v023),
    (24, "rate_limit_persistente", aplicar_v024),
    (25, "avaliacao_empresa", aplicar_v025),
    (26, "raio_coleta_domiciliar", aplicar_v026),
    (27, "gamificacao", aplicar_v027),
    (28, "doacoes", aplicar_v028),
    (29, "historico_pontos_base", aplicar_v029),
    (30, "storage_fotos", aplicar_v030),
    (31, "push_tokens", aplicar_v031),
    (32, "pagamentos_psp", aplicar_v032),
    (33, "destaque_pontos_mapa", aplicar_v033),
)


def _criar_tabela_controle(conn) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS schema_migration (
            versao INTEGER PRIMARY KEY,
            nome TEXT NOT NULL UNIQUE,
            aplicada_em TEXT NOT NULL
        )
    """)


def versao_atual(conn) -> int:
    _criar_tabela_controle(conn)
    row = conn.execute(
        "SELECT COALESCE(MAX(versao), 0) AS versao FROM schema_migration"
    ).fetchone()
    return int(row["versao"] if hasattr(row, "keys") else row[0])


def executar_migrations(conn) -> None:
    """Executa uma única vez cada migration, em transação individual."""
    _criar_tabela_controle(conn)
    aplicadas = {
        row[0] for row in conn.execute("SELECT versao FROM schema_migration")
    }

    for versao, nome, aplicar in MIGRATIONS:
        if versao in aplicadas:
            continue
        with conn:
            aplicar(conn)
            conn.execute(
                "INSERT INTO schema_migration (versao, nome, aplicada_em) "
                "VALUES (?, ?, ?)",
                (versao, nome, datetime.now(timezone.utc).isoformat()),
            )
