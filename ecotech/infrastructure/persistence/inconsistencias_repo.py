"""Repositório da Central Administrativa de Inconsistências Acionável."""


class InconsistenciasAdminRepoMixin:
    """Mixin do Dados para consolidar e atuar sobre pendências administrativas."""

    def conciliar_financeiro(self) -> dict:
        """Compara valores em centavos por titular e referência, sem alterar o livro."""
        linhas = self.conn.execute("""
            WITH movimentos AS (
                SELECT usuario_id, saque_id,
                       SUM(tipo = 'RESERVA_SAQUE') AS reservas,
                       SUM(CASE WHEN tipo = 'RESERVA_SAQUE' THEN valor_centavos ELSE 0 END) AS reservado,
                       SUM(tipo = 'SAQUE_PAGO') AS pagamentos,
                       SUM(tipo = 'ESTORNO_SAQUE') AS estornos,
                       SUM(CASE WHEN tipo != 'RESERVA_SAQUE' THEN valor_centavos ELSE 0 END) AS baixado
                FROM lancamento_financeiro
                WHERE tipo IN ('RESERVA_SAQUE', 'SAQUE_PAGO', 'ESTORNO_SAQUE')
                GROUP BY usuario_id, saque_id
            ), saques AS (
                SELECT s.id, LOWER(s.status) AS estado,
                       COALESCE(NULLIF(s.valor_centavos, 0), CAST(ROUND(s.valor * 100) AS INTEGER)) AS valor,
                       m.*
                FROM saque s LEFT JOIN movimentos m
                    ON m.saque_id = s.id AND m.usuario_id = s.id_usuario
            ), repasses AS (
                SELECT usuario_id, solicitacao_id,
                       SUM(tipo = 'CREDITO_PENDENTE') AS creditos,
                       SUM(tipo = 'LIBERACAO_REPASSE') AS liberacoes,
                       SUM(CASE WHEN status = 'pendente' THEN valor_centavos ELSE 0 END) AS credito,
                       SUM(CASE WHEN tipo = 'LIBERACAO_REPASSE' THEN valor_centavos ELSE 0 END) AS liberado
                FROM lancamento_financeiro
                WHERE tipo IN ('CREDITO_PENDENTE', 'AJUSTE_OVERRIDE', 'LIBERACAO_REPASSE')
                GROUP BY usuario_id, solicitacao_id
            ), diferencas(grupo, referencia, motivo, esperado, registrado) AS (
                SELECT 'reserva', id,
                       CASE WHEN COALESCE(reservas, 0) = 0 THEN 'Saque sem reserva'
                            WHEN reservas > 1 THEN 'Reserva duplicada'
                            ELSE 'Valor da reserva divergente' END,
                       valor, COALESCE(reservado, 0)
                FROM saques
                WHERE (COALESCE(reservas, 0) != 1 OR valor != reservado)
                  AND (estado NOT IN ('cancelado', 'estornado') OR saque_id IS NOT NULL)
                UNION ALL
                SELECT 'reserva', id, 'Baixa incompatível com o estado do saque',
                       CASE WHEN estado IN ('pago', 'concluido', 'estornado', 'cancelado')
                            THEN valor ELSE 0 END, baixado
                FROM saques
                WHERE reservas = 1 AND valor = reservado AND (
                    pagamentos != (estado IN ('pago', 'concluido'))
                    OR estornos != (estado IN ('estornado', 'cancelado'))
                    OR (pagamentos + estornos > 0 AND baixado != valor)
                )
                UNION ALL
                SELECT 'reserva', m.saque_id, 'Lançamento sem saque correspondente',
                       0, COALESCE(NULLIF(m.reservado, 0), m.baixado)
                FROM movimentos m
                WHERE NOT EXISTS (
                    SELECT 1 FROM saque s WHERE s.id = m.saque_id AND s.id_usuario = m.usuario_id
                )
                UNION ALL
                SELECT 'repasse', solicitacao_id,
                       CASE WHEN liberacoes > 1 THEN 'Repasse duplicado'
                            WHEN creditos > 1 THEN 'Crédito duplicado'
                            WHEN credito <= 0 THEN 'Repasse sem crédito correspondente'
                            ELSE 'Valor do repasse divergente' END,
                       credito, liberado
                FROM repasses
                WHERE creditos > 1 OR liberacoes > 1
                   OR (liberacoes = 1 AND (credito <= 0 OR credito != liberado))
                UNION ALL
                SELECT 'historico', COALESCE(NULLIF(e.id_solicitacao, ''), e.id),
                       'Entrega antiga sem lançamento financeiro',
                       CAST(ROUND(e.valor * 100) AS INTEGER), 0
                FROM entrega e
                LEFT JOIN repasses r ON r.solicitacao_id = e.id_solicitacao AND r.usuario_id = e.id_usuario
                WHERE LOWER(e.status) IN ('finalizado', 'pago', 'concluido') AND e.valor > 0
                  AND r.solicitacao_id IS NULL
                  AND NOT EXISTS (
                      SELECT 1 FROM transacao_pontos t
                      WHERE t.usuario_id = e.id_usuario AND t.solicitacao_id = e.id_solicitacao
                  )
            )
            SELECT *, COUNT(*) OVER () AS total
            FROM diferencas
            ORDER BY grupo = 'historico', ABS(esperado - registrado) DESC, grupo, referencia
            LIMIT 50
        """).fetchall()
        return {
            'total': linhas[0]['total'] if linhas else 0,
            'itens': [
                {
                    'grupo': r['grupo'], 'referencia': r['referencia'] or '',
                    'motivo': r['motivo'], 'valor_referencia': r['esperado'] / 100,
                    'valor_registrado': r['registrado'] / 100,
                }
                for r in linhas
            ],
        }

    def buscar_central_inconsistencias(self) -> dict:
        disputas = [
            {
                'solicitacao_id': r['id'],
                'cidadao_nome': r['cidadao_nome'] or '',
                'empresa_nome': r['empresa_nome'] or '',
                'peso_estimado_kg': float(r['peso_estimado_kg'] or 0),
                'peso_confirmado_kg': (
                    float(r['peso_confirmado_kg'])
                    if r['peso_confirmado_kg'] is not None else None
                ),
                'motivo': r['peso_contestacao_motivo'] or '',
                'estado': r['estado'] or '',
            }
            for r in self.conn.execute("""
                SELECT s.id, s.estado, s.peso_estimado_kg, s.peso_confirmado_kg,
                       s.peso_contestacao_motivo,
                       uc.nome AS cidadao_nome,
                       COALESCE(ue.nome, up.nome, '') AS empresa_nome
                FROM solicitacao_descarte s
                LEFT JOIN usuario uc ON uc.id = s.id_usuario
                LEFT JOIN usuario ue ON ue.id = s.empresa_responsavel_id
                LEFT JOIN ponto_coleta pc ON pc.id = s.id_ponto_coleta
                LEFT JOIN usuario up ON up.id = pc.id_empresa
                WHERE s.status_peso = 'em_disputa'
                ORDER BY s.data_criacao DESC
                LIMIT 50
            """).fetchall()
        ]

        saques_pendentes = [
            {
                'id': r['id'],
                'id_usuario': r['id_usuario'],
                'usuario_nome': r['usuario_nome'] or '',
                'valor': round(float(r['valor'] or 0), 2),
                'metodo': r['metodo'] or 'Pix',
                'titular': r['titular'] or '',
                'chave_pix': r['chave_pix'] or '',
                'data_solicitacao': r['criado_em'] or r['data'] or '',
            }
            for r in self.conn.execute(f"""
                SELECT s.id, s.id_usuario, u.nome AS usuario_nome, s.valor,
                       s.metodo, s.titular, s.chave_pix, s.data, s.criado_em
                FROM saque s
                LEFT JOIN usuario u ON u.id = s.id_usuario
                WHERE LOWER(s.status) = 'pendente'
                ORDER BY REPLACE(COALESCE(NULLIF(TRIM(s.criado_em), ''), {self._expr_iso_data('s.data')}), 'T', ' ') DESC, s.rowid DESC
                LIMIT 50
            """).fetchall()
        ]

        alertas_sub = [
            {
                'id': r['id'],
                'solicitacao_id': r['solicitacao_id'],
                'empresa_id': r['empresa_id'],
                'empresa_nome': r['empresa_nome'] or '',
                'classe': r['classe'] or '',
                'valor_proposto_reais': round(int(r['valor_proposto_centavos']) / 100.0, 2),
                'valor_final_reais': round(int(r['valor_final_centavos']) / 100.0, 2),
                'mediana_classe_reais': round(int(r['mediana_classe_centavos']) / 100.0, 2),
                'motivo': r['motivo'] or '',
                'criado_em': r['criado_em'] or '',
            }
            for r in self.conn.execute("""
                SELECT a.*, u.nome AS empresa_nome
                FROM alerta_subfaturamento a
                LEFT JOIN usuario u ON u.id = a.empresa_id
                WHERE a.resolvido = 0
                ORDER BY a.criado_em DESC
                LIMIT 50
            """).fetchall()
        ]

        esgotados = [
            {
                'solicitacao_id': r['id'],
                'cidadao_nome': r['cidadao_nome'] or '',
                'data_criacao': r['data_criacao'] or '',
                'despacho_esgotado_em': r['despacho_esgotado_em'] or '',
                'redespachos_count': int(r['redespachos_count'] or 0),
            }
            for r in self.conn.execute("""
                SELECT s.id, s.data_criacao, s.despacho_esgotado_em, s.redespachos_count,
                       u.nome AS cidadao_nome
                FROM solicitacao_descarte s
                LEFT JOIN usuario u ON u.id = s.id_usuario
                WHERE s.estado = 'BUSCANDO_EMPRESA' AND s.despacho_esgotado_em IS NOT NULL
                ORDER BY s.despacho_esgotado_em DESC
                LIMIT 50
            """).fetchall()
        ]

        mtr_rascunho = [
            {
                'solicitacao_id': r['id'],
                'empresa_nome': r['empresa_nome'] or '',
                'concluida_em': r['concluida_em'] or r['data_criacao'] or '',
            }
            for r in self.conn.execute("""
                SELECT s.id, s.concluida_em, s.data_criacao,
                       COALESCE(ue.nome, up.nome, '') AS empresa_nome
                FROM solicitacao_descarte s
                LEFT JOIN usuario ue ON ue.id = s.empresa_responsavel_id
                LEFT JOIN ponto_coleta pc ON pc.id = s.id_ponto_coleta
                LEFT JOIN usuario up ON up.id = pc.id_empresa
                WHERE s.mtr_status = 'rascunho'
                  AND LOWER(s.estado) IN ('finalizada', 'reciclado', 'reutilizado', 'descartado')
                ORDER BY s.concluida_em DESC
                LIMIT 50
            """).fetchall()
        ]

        conciliacao = self.conciliar_financeiro()
        resumo = {
            'divergencias_financeiras': conciliacao['total'],
            'disputas_peso': len(disputas),
            'saques_pendentes': len(saques_pendentes),
            'alertas_subfaturamento': len(alertas_sub),
            'despacho_esgotado': len(esgotados),
            'mtr_rascunho_pendente': len(mtr_rascunho),
            'total_pendencias': (
                len(disputas)
                + len(saques_pendentes)
                + len(alertas_sub)
                + len(esgotados)
                + len(mtr_rascunho)
                + conciliacao['total']
            ),
        }
        return {
            'resumo': resumo,
            'conciliacao_financeira': conciliacao,
            'disputas_peso': disputas,
            'saques_pendentes': saques_pendentes,
            'alertas_subfaturamento': alertas_sub,
            'despacho_esgotado': esgotados,
            'mtr_rascunho_pendente': mtr_rascunho,
        }

    def resolver_alerta_subfaturamento(
        self, alerta_id: str, admin_id: str, nota: str = ''
    ) -> dict:
        row = self.conn.execute(
            "SELECT * FROM alerta_subfaturamento WHERE id = ?",
            (alerta_id,),
        ).fetchone()
        if not row:
            raise LookupError('Alerta de subfaturamento nao encontrado')
        with self.conn:
            self.conn.execute(
                "UPDATE alerta_subfaturamento SET resolvido = 1 WHERE id = ?",
                (alerta_id,),
            )
            abertos = self.conn.execute(
                "SELECT COUNT(*) FROM alerta_subfaturamento WHERE solicitacao_id = ? AND resolvido = 0",
                (row['solicitacao_id'],),
            ).fetchone()[0]
            if abertos == 0:
                self.conn.execute(
                    "UPDATE solicitacao_descarte SET alerta_subfaturamento = 0 WHERE id = ?",
                    (row['solicitacao_id'],),
                )
        if nota.strip():
            self.salvar_historico_rastreamento(
                row['solicitacao_id'],
                f'Alerta de subfaturamento revisado pelo admin ({admin_id}): {nota.strip()}',
            )
        return {
            'id': alerta_id,
            'solicitacao_id': row['solicitacao_id'],
            'resolvido': True,
        }
