"""Mixin SQLite para histórico imutável de pesagem, aprovação e disputa (regra 0.3)."""

from __future__ import annotations

import json
import math
from decimal import Decimal
import uuid
from datetime import datetime, timedelta


class AuditoriaPesoRepoMixin:
    """Persistência atômica de aferições de peso, contestação do cidadão e decisão admin."""

    LIMIAR_DIVERGENCIA_PERCENTUAL = 20.0
    PRAZO_APROVACAO_PESO_HORAS = 24

    def registrar_pesagem_auditada(
        self,
        solicitacao_id: str,
        peso_aferido_kg: float,
        autor_id: str,
        autor_tipo: str,
        justificativa: str = '',
        foto_id: str | None = None,
        agora: str | None = None,
    ) -> dict:
        peso = round(float(peso_aferido_kg), 3)
        if not math.isfinite(peso) or peso <= 0:
            raise ValueError('O peso aferido deve ser maior que zero.')
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        agora_dt = datetime.fromisoformat(agora_iso)
        ts = agora_dt.strftime('%d/%m/%Y %H:%M:%S')
        justificativa_limpa = (justificativa or '').strip()[:500]

        with self.transacao_imediata():
            sol = self.conn.execute("""
                SELECT sd.*, COALESCE(sd.empresa_responsavel_id, pc.id_empresa) AS empresa_efetiva_id
                FROM solicitacao_descarte sd
                LEFT JOIN ponto_coleta pc ON pc.id = sd.id_ponto_coleta
                WHERE sd.id = ?
            """, (solicitacao_id,)).fetchone()
            if not sol:
                raise LookupError('Solicitação não encontrada.')
            if autor_tipo == 'empresa' and sol['empresa_efetiva_id'] != autor_id:
                raise ValueError('Empresa sem atribuição para esta pesagem.')
            if sol['status_peso'] == 'em_disputa' or self.tem_pesagem_divergente_pendente(solicitacao_id):
                raise ValueError('Aguarde a resolução da divergência de peso.')
            if foto_id:
                self.validar_foto_da_solicitacao(solicitacao_id, foto_id)
            estimado = float(sol['peso_estimado_kg'] or 0.0)
            if estimado <= 0:
                estimado = self._peso_solicitacao_interno(solicitacao_id)
            diferenca_kg = round(peso - estimado, 3)
            diferenca_pct = (
                round((peso - estimado) / estimado * 100.0, 1)
                if estimado > 0 else 0.0
            )
            divergencia_relevante = (
                estimado > 0 and abs(Decimal(str(peso)) - Decimal(str(estimado))) * 100
                >= Decimal(str(estimado)) * Decimal(str(self.LIMIAR_DIVERGENCIA_PERCENTUAL))
            )
            if divergencia_relevante:
                if not justificativa_limpa:
                    raise ValueError(
                        'Divergência de peso >= 20% exige justificativa obrigatória.'
                    )
                if not foto_id:
                    raise ValueError(
                        'Divergência de peso >= 20% exige foto obrigatória da pesagem.'
                    )

            prazo_em = (
                agora_dt + timedelta(hours=self.PRAZO_APROVACAO_PESO_HORAS)
            ).isoformat(timespec='seconds')
            registro_id = str(uuid.uuid4())
            self.conn.execute("""
                INSERT INTO pesagem_historico (
                    id, solicitacao_id, peso_estimado_kg, peso_aferido_kg,
                    diferenca_kg, diferenca_percentual, divergencia_relevante,
                    justificativa, foto_id, autor_id, autor_tipo, origem, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'afericao_empresa', ?)
            """, (
                registro_id, solicitacao_id, round(estimado, 3), peso,
                diferenca_kg, diferenca_pct, int(divergencia_relevante),
                justificativa_limpa, foto_id, autor_id, autor_tipo, agora_iso,
            ))
            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET peso_confirmado_kg = ?,
                    peso_confirmado_por = ?,
                    peso_confirmado_em = ?,
                    status_peso = 'pendente_aprovacao',
                    peso_prazo_aprovacao_em = ?
                WHERE id = ?
            """, (peso, autor_id, agora_iso, prazo_em, solicitacao_id))
            msg_hist = f'Peso aferido no recebimento: {peso:g} kg'
            if divergencia_relevante:
                msg_hist += f' (divergência {diferenca_pct:+.1f}% — {justificativa_limpa})'
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (solicitacao_id, ts, msg_hist))
            self.conn.execute("""
                INSERT OR IGNORE INTO notificacao
                    (id_usuario, timestamp, mensagem, chave_idempotencia)
                VALUES (?, ?, ?, ?)
            """, (
                sol['id_usuario'], ts,
                f'A empresa aferiu {peso:g} kg na coleta #{solicitacao_id[:8]} '
                f'(estimado: {estimado:g} kg). Confira e aprove ou conteste em até '
                f'{self.PRAZO_APROVACAO_PESO_HORAS}h.',
                f'solicitacao:{solicitacao_id}:pesagem:{registro_id}',
            ))
            return {
                'id': registro_id,
                'solicitacao_id': solicitacao_id,
                'peso_estimado_kg': round(estimado, 3),
                'peso_confirmado_kg': peso,
                'peso_origem': 'aferido',
                'diferenca_kg': diferenca_kg,
                'diferenca_percentual': diferenca_pct,
                'divergencia_relevante': divergencia_relevante,
                'justificativa': justificativa_limpa,
                'foto_id': foto_id,
                'status_peso': 'pendente_aprovacao',
                'prazo_aprovacao_em': prazo_em,
            }

    def responder_pesagem_cidadao(
        self,
        solicitacao_id: str,
        cidadao_id: str,
        decisao: str,
        motivo: str = '',
        agora: str | None = None,
    ) -> dict:
        decisao_norm = (decisao or '').strip().lower()
        if decisao_norm not in ('aprovar', 'contestar'):
            raise ValueError("Decisão deve ser 'aprovar' ou 'contestar'.")
        motivo_limpo = (motivo or '').strip()[:500]
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')

        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            sol = self.conn.execute("""
                SELECT sd.*, COALESCE(sd.empresa_responsavel_id, pc.id_empresa) AS empresa_efetiva_id
                FROM solicitacao_descarte sd
                LEFT JOIN ponto_coleta pc ON pc.id = sd.id_ponto_coleta
                WHERE sd.id = ?
            """, (solicitacao_id,)).fetchone()
            if not sol:
                raise LookupError('Solicitação não encontrada.')
            if sol['id_usuario'] != cidadao_id:
                raise PermissionError('Apenas o cidadão titular pode responder à pesagem.')
            if sol['peso_confirmado_kg'] is None:
                raise ValueError('Ainda não há peso aferido para conferir.')
            status_atual = (sol['status_peso'] or 'estimado').lower()
            if status_atual in ('aprovado', 'resolvido_admin'):
                raise ValueError('A pesagem desta solicitação já foi consolidada.')
            if status_atual == 'em_disputa' and decisao_norm == 'contestar':
                raise ValueError('Esta pesagem já está em disputa administrativa.')

            if decisao_norm == 'aprovar':
                self.conn.execute("""
                    UPDATE solicitacao_descarte
                    SET status_peso = 'aprovado'
                    WHERE id = ?
                """, (solicitacao_id,))
                self.conn.execute("""
                    INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                    VALUES (?, ?, ?)
                """, (solicitacao_id, ts, 'Cidadão aprovou o peso aferido.'))
                if sol['empresa_efetiva_id']:
                    self.conn.execute("""
                        INSERT OR IGNORE INTO notificacao
                            (id_usuario, timestamp, mensagem, chave_idempotencia)
                        VALUES (?, ?, ?, ?)
                    """, (
                        sol['empresa_efetiva_id'], ts,
                        f'O cidadão aprovou o peso aferido da coleta #{solicitacao_id[:8]}.',
                        f'solicitacao:{solicitacao_id}:peso_aprovado',
                    ))
                novo_status = 'aprovado'
            else:
                self.conn.execute("""
                    UPDATE solicitacao_descarte
                    SET status_peso = 'em_disputa',
                        peso_contestacao_motivo = ?,
                        peso_contestado_em = ?
                    WHERE id = ?
                """, (motivo_limpo or 'Divergência contestada pelo cidadão', agora_iso, solicitacao_id))
                self.conn.execute("""
                    INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                    VALUES (?, ?, ?)
                """, (
                    solicitacao_id, ts,
                    'Cidadão contestou o peso aferido (disputa enviada à administração)'
                    + (f': {motivo_limpo}' if motivo_limpo else '.'),
                ))
                self.conn.execute("""
                    INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                    VALUES ('DISPUTA_PESO_ABERTA', ?, ?, ?)
                """, (
                    solicitacao_id,
                    json.dumps({
                        'cidadao_id': cidadao_id,
                        'peso_confirmado_kg': sol['peso_confirmado_kg'],
                        'motivo': motivo_limpo,
                    }, sort_keys=True),
                    agora_iso,
                ))
                if sol['empresa_efetiva_id']:
                    self.conn.execute("""
                        INSERT OR IGNORE INTO notificacao
                            (id_usuario, timestamp, mensagem, chave_idempotencia)
                        VALUES (?, ?, ?, ?)
                    """, (
                        sol['empresa_efetiva_id'], ts,
                        f'O cidadão contestou o peso da coleta #{solicitacao_id[:8]}. A liquidação ficará pausada até análise administrativa.',
                        f'solicitacao:{solicitacao_id}:peso_contestado:empresa',
                    ))
                self._notificar_admins_interno(
                    f'Disputa de peso aberta na coleta #{solicitacao_id[:8]} ({motivo_limpo or "sem motivo informado"}).',
                    f'solicitacao:{solicitacao_id}:disputa_peso',
                    agora_iso,
                )
                novo_status = 'em_disputa'

            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'status_peso': novo_status,
                'motivo': motivo_limpo,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def resolver_disputa_peso_admin(
        self,
        solicitacao_id: str,
        admin_id: str,
        peso_final_kg: float,
        justificativa: str,
        agora: str | None = None,
    ) -> dict:
        peso = round(float(peso_final_kg), 3)
        if peso <= 0:
            raise ValueError('Informe um peso final maior que zero.')
        justificativa_limpa = (justificativa or '').strip()[:500]
        if not justificativa_limpa:
            raise ValueError('Informe a justificativa administrativa da decisão.')
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')

        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            sol = self.conn.execute("""
                SELECT sd.*, COALESCE(sd.empresa_responsavel_id, pc.id_empresa) AS empresa_efetiva_id
                FROM solicitacao_descarte sd
                LEFT JOIN ponto_coleta pc ON pc.id = sd.id_ponto_coleta
                WHERE sd.id = ?
            """, (solicitacao_id,)).fetchone()
            if not sol:
                raise LookupError('Solicitação não encontrada.')
            estimado = float(sol['peso_estimado_kg'] or 0.0)
            diferenca_kg = round(peso - estimado, 3)
            diferenca_pct = (
                round((peso - estimado) / estimado * 100.0, 1)
                if estimado > 0 else 0.0
            )
            registro_id = str(uuid.uuid4())
            self.conn.execute("""
                INSERT INTO pesagem_historico (
                    id, solicitacao_id, peso_estimado_kg, peso_aferido_kg,
                    diferenca_kg, diferenca_percentual, divergencia_relevante,
                    justificativa, foto_id, autor_id, autor_tipo, origem, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, 'administrador', 'resolucao_admin', ?)
            """, (
                registro_id, solicitacao_id, round(estimado, 3), peso,
                diferenca_kg, diferenca_pct,
                int(estimado > 0 and abs(diferenca_pct) >= self.LIMIAR_DIVERGENCIA_PERCENTUAL),
                justificativa_limpa, admin_id, agora_iso,
            ))
            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET peso_confirmado_kg = ?,
                    status_peso = 'resolvido_admin',
                    peso_resolvido_por = ?,
                    peso_resolvido_em = ?,
                    peso_resolucao_justificativa = ?
                WHERE id = ?
            """, (peso, admin_id, agora_iso, justificativa_limpa, solicitacao_id))
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (
                solicitacao_id, ts,
                f'Disputa de peso resolvida pela administração: {peso:g} kg ({justificativa_limpa})',
            ))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('DISPUTA_PESO_RESOLVIDA', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps({'admin_id': admin_id, 'peso_final_kg': peso}, sort_keys=True),
                agora_iso,
            ))
            for uid, suf in ((sol['id_usuario'], 'cidadao'), (sol['empresa_efetiva_id'], 'empresa')):
                if uid:
                    self.conn.execute("""
                        INSERT OR IGNORE INTO notificacao
                            (id_usuario, timestamp, mensagem, chave_idempotencia)
                        VALUES (?, ?, ?, ?)
                    """, (
                        uid, ts,
                        f'A administração definiu o peso final da coleta #{solicitacao_id[:8]} em {peso:g} kg.',
                        f'solicitacao:{solicitacao_id}:disputa_resolvida:{suf}:{registro_id}',
                    ))
            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'peso_confirmado_kg': peso,
                'status_peso': 'resolvido_admin',
                'justificativa': justificativa_limpa,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def listar_historico_pesagem(self, solicitacao_id: str):
        return self.conn.execute("""
            SELECT p.*, u.nome AS autor_nome
            FROM pesagem_historico p
            LEFT JOIN usuario u ON u.id = p.autor_id
            WHERE p.solicitacao_id = ?
            ORDER BY p.criado_em ASC, p.id ASC
        """, (solicitacao_id,)).fetchall()

    def tem_pesagem_divergente_pendente(
        self, solicitacao_id: str, agora: str | None = None
    ) -> bool:
        """Retorna True se houver divergência >= 20% ainda aguardando resposta do cidadão no prazo."""
        sol = self.conn.execute("""
            SELECT status_peso, peso_prazo_aprovacao_em
            FROM solicitacao_descarte
            WHERE id = ?
        """, (solicitacao_id,)).fetchone()
        if not sol or str(sol['status_peso'] or '').lower() != 'pendente_aprovacao':
            return False
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        prazo = str(sol['peso_prazo_aprovacao_em'] or '').strip()
        if prazo and prazo <= agora_iso:
            return False
        ultima = self.conn.execute("""
            SELECT divergencia_relevante
            FROM pesagem_historico
            WHERE solicitacao_id = ?
            ORDER BY criado_em DESC, rowid DESC
            LIMIT 1
        """, (solicitacao_id,)).fetchone()
        return bool(ultima and int(ultima['divergencia_relevante'] or 0) == 1)
