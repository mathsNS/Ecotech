"""Persistência de avaliações do serviço da empresa feitas pelo cidadão."""

from __future__ import annotations

import json
import uuid
from datetime import datetime, timezone


CRITERIOS_POR_MODALIDADE = {
    'domiciliar': (
        'pontualidade',
        'atendimento_coletor',
        'transparencia_peso',
    ),
    'entrega_ponto': (
        'organizacao_ponto',
        'rapidez_atendimento',
        'transparencia_peso',
    ),
}


class AvaliacaoEmpresaRepoMixin:
    """Mixin de persistência para avaliações de coleta domiciliar e entrega em ponto."""

    def registrar_avaliacao_empresa(
        self,
        *,
        solicitacao_id: str,
        cidadao_id: str,
        empresa_id: str,
        tipo_coleta: str,
        nota: int,
        criterios: dict | None = None,
        comentario: str = '',
    ) -> dict:
        if not isinstance(nota, int) or nota < 1 or nota > 5:
            raise ValueError('Informe uma nota inteira entre 1 e 5.')
        modalidade = (
            'entrega_ponto'
            if (tipo_coleta or '').strip() == 'entrega_ponto'
            else 'domiciliar'
        )
        existente = self.buscar_avaliacao_empresa_solicitacao(solicitacao_id)
        if existente is not None:
            raise FileExistsError('Esta solicitação já foi avaliada.')

        criterios_limpos = {}
        permitidos = set(CRITERIOS_POR_MODALIDADE[modalidade])
        for chave, valor in (criterios or {}).items():
            if chave not in permitidos:
                continue
            try:
                nota_criterio = int(valor)
            except (TypeError, ValueError):
                continue
            if 1 <= nota_criterio <= 5:
                criterios_limpos[chave] = nota_criterio

        avaliacao_id = f'aval-{uuid.uuid4().hex[:12]}'
        agora = datetime.now(timezone.utc).isoformat()
        texto = (comentario or '').strip()[:500]
        with self.conn:
            self.conn.execute(
                """
                INSERT INTO avaliacao_empresa (
                    id, solicitacao_id, cidadao_id, empresa_id,
                    tipo_coleta, nota, criterios_json, comentario, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    avaliacao_id,
                    solicitacao_id,
                    cidadao_id,
                    empresa_id,
                    modalidade,
                    nota,
                    json.dumps(criterios_limpos, ensure_ascii=False),
                    texto,
                    agora,
                ),
            )
        return self.buscar_avaliacao_empresa_solicitacao(solicitacao_id)

    def buscar_avaliacao_empresa_solicitacao(
        self, solicitacao_id: str
    ) -> dict | None:
        row = self.conn.execute(
            """
            SELECT id, solicitacao_id, cidadao_id, empresa_id,
                   tipo_coleta, nota, criterios_json, comentario, criado_em
            FROM avaliacao_empresa
            WHERE solicitacao_id = ?
            """,
            (solicitacao_id,),
        ).fetchone()
        if row is None:
            return None
        try:
            criterios = json.loads(row['criterios_json'] or '{}')
            if not isinstance(criterios, dict):
                criterios = {}
        except ValueError:
            criterios = {}
        return {
            'id': row['id'],
            'solicitacao_id': row['solicitacao_id'],
            'cidadao_id': row['cidadao_id'],
            'empresa_id': row['empresa_id'],
            'tipo_coleta': row['tipo_coleta'],
            'nota': int(row['nota']),
            'criterios': criterios,
            'comentario': row['comentario'] or '',
            'criado_em': row['criado_em'],
        }

    def resumo_avaliacoes_empresa(self, empresa_id: str) -> dict:
        row = self.conn.execute(
            """
            SELECT COUNT(*) AS total, COALESCE(AVG(nota), 0) AS media
            FROM avaliacao_empresa
            WHERE empresa_id = ?
            """,
            (empresa_id,),
        ).fetchone()
        total = int(row['total'] or 0) if row else 0
        media = round(float(row['media'] or 0.0), 2) if total > 0 else 0.0
        return {'total': total, 'media': media}

    def listar_extrato_carteira_cidadao(self, usuario_id: str) -> dict:
        """Retorna os pedidos que compõem o saldo pendente e o saldo disponível."""
        rows = self.conn.execute(
            """
            SELECT l.solicitacao_id, l.tipo, l.status, l.valor_centavos,
                   l.descricao, l.criado_em, s.tipo_coleta,
                   COALESCE(u_resp.nome, u_ponto.nome, 'Empresa parceira') AS empresa_nome
            FROM lancamento_financeiro l
            LEFT JOIN solicitacao_descarte s ON s.id = l.solicitacao_id
            LEFT JOIN ponto_coleta p ON p.id = s.id_ponto_coleta
            LEFT JOIN usuario u_resp ON u_resp.id = s.empresa_responsavel_id
            LEFT JOIN usuario u_ponto ON u_ponto.id = p.id_empresa
            WHERE l.usuario_id = ?
              AND l.tipo IN ('CREDITO_PENDENTE', 'LIBERACAO_REPASSE', 'AJUSTE_OVERRIDE')
            ORDER BY l.criado_em DESC, l.rowid DESC
            """,
            (usuario_id,),
        ).fetchall()

        por_coleta = {}
        for row in rows:
            por_coleta.setdefault(row['solicitacao_id'], []).append(row)

        pendentes = []
        disponiveis = []
        for solicitacao_id, movimentos in por_coleta.items():
            ultimo = movimentos[0]
            liberado = any(m['tipo'] == 'LIBERACAO_REPASSE' for m in movimentos)
            # A liberação substitui o crédito pendente, sem somá-lo novamente.
            status = 'disponivel' if liberado else 'pendente'
            valor = sum(m['valor_centavos'] for m in movimentos if m['status'] == status)
            if valor <= 0:
                continue
            itens = disponiveis if liberado else pendentes
            itens.append({
                'solicitacao_id': solicitacao_id or '',
                'empresa': ultimo['empresa_nome'],
                'valor': valor / 100,
                'data': ultimo['criado_em'],
                'status': 'Disponível' if liberado else 'Pendente de repasse',
                'tipo_coleta': ultimo['tipo_coleta'] or 'domiciliar',
                'descricao': ultimo['descricao'],
                'linha_tempo': [
                    {
                        'tipo': m['tipo'],
                        'data': m['criado_em'],
                        'valor': m['valor_centavos'] / 100,
                    }
                    for m in reversed(movimentos)
                ],
            })

        # Complementa com entregas finalizadas legadas que não passaram pelo ledger.
        if not disponiveis:
            entregas = self.conn.execute(
                """
                SELECT e.id_solicitacao AS solicitacao_id,
                       e.status,
                       e.valor,
                       e.empresa AS empresa_nome,
                       e.data,
                       e.hora,
                       COALESCE(s.tipo_coleta, 'domiciliar') AS tipo_coleta
                FROM entrega e
                LEFT JOIN solicitacao_descarte s ON s.id = e.id_solicitacao
                WHERE e.id_usuario = ?
                  AND LOWER(COALESCE(e.status, '')) IN ('finalizado', 'pago', 'concluido')
                  AND NOT EXISTS (
                      SELECT 1 FROM transacao_pontos t WHERE t.solicitacao_id = e.id_solicitacao
                  )
                  AND NOT EXISTS (
                      SELECT 1 FROM lancamento_financeiro f WHERE f.solicitacao_id = e.id_solicitacao
                  )
                ORDER BY e.rowid DESC
                LIMIT 30
                """,
                (usuario_id,),
            ).fetchall()
            for row in entregas:
                valor = round(float(row['valor'] or 0), 2)
                if valor <= 0:
                    continue
                data_ref = f"{row['data'] or ''} {row['hora'] or ''}".strip()
                disponiveis.append({
                    'solicitacao_id': row['solicitacao_id'] or '',
                    'empresa': row['empresa_nome'] or 'Empresa parceira',
                    'valor': valor,
                    'data': data_ref,
                    'status': 'Histórico sem repasse confirmado',
                    'linha_tempo': [],
                    'tipo_coleta': row['tipo_coleta'] or 'domiciliar',
                    'descricao': 'Crédito de descarte concluído',
                })

        return {
            'extrato_pendente': pendentes,
            'extrato_disponivel': disponiveis,
        }
