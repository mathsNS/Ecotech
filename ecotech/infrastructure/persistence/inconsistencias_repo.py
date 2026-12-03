"""Repositório da Central Administrativa de Inconsistências Acionável."""


class InconsistenciasAdminRepoMixin:
    """Mixin do Dados para consolidar e atuar sobre pendências administrativas."""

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

        resumo = {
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
            ),
        }
        return {
            'resumo': resumo,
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
