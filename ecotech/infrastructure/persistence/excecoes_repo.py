"""Mixin SQLite para exceções operacionais: cancelamento, desistência e no-show."""

from __future__ import annotations

import json
import uuid
from datetime import datetime


class ExcecoesOperacionaisRepoMixin:
    """Operações atômicas de cancelamento, desistência com redespacho e no-show."""

    def _peso_solicitacao_interno(self, solicitacao_id: str) -> float:
        row = self.conn.execute("""
            SELECT COALESCE(SUM(d.peso_kg * i.quantidade), 0.0) AS peso
            FROM item_descarte i
            JOIN dispositivo d ON d.id = i.id_dispositivo
            WHERE i.id_solicitacao = ?
        """, (solicitacao_id,)).fetchone()
        peso = float(row['peso'] or 0.0) if row else 0.0
        if peso <= 0:
            sol = self.conn.execute(
                "SELECT peso_estimado_kg FROM solicitacao_descarte WHERE id = ?",
                (solicitacao_id,),
            ).fetchone()
            peso = float(sol['peso_estimado_kg'] or 0.0) if sol else 0.0
        return round(peso, 3)

    def _notificar_admins_interno(
        self, mensagem: str, chave_prefixo: str, agora: str
    ) -> None:
        ts = datetime.fromisoformat(agora).strftime('%d/%m/%Y %H:%M:%S')
        admins = self.conn.execute(
            "SELECT id FROM usuario WHERE tipo = 'administrador' AND ativo = 1"
        ).fetchall()
        for adm in admins:
            self.conn.execute("""
                INSERT OR IGNORE INTO notificacao
                    (id_usuario, timestamp, mensagem, chave_idempotencia)
                VALUES (?, ?, ?, ?)
            """, (adm['id'], ts, mensagem, f'{chave_prefixo}:{adm["id"]}'))

    def registrar_ocorrencia_solicitacao(
        self,
        solicitacao_id: str,
        tipo: str,
        autor_id: str,
        autor_tipo: str,
        motivo: str = '',
        detalhes: dict | None = None,
        agora: str | None = None,
    ) -> None:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        with self.conn:
            self.conn.execute("""
                INSERT INTO solicitacao_ocorrencia
                    (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                str(uuid.uuid4()), solicitacao_id, tipo, autor_id, autor_tipo,
                (motivo or '')[:500], json.dumps(detalhes or {}, sort_keys=True),
                agora_iso,
            ))

    def registrar_esgotamento_redespacho(
        self,
        solicitacao_id: str,
        autor_id: str,
        motivo: str,
        tentativa: int,
        agora: str,
    ) -> None:
        ts = datetime.fromisoformat(agora).strftime('%d/%m/%Y %H:%M:%S')
        with self.conn:
            sol = self.conn.execute(
                "SELECT id_usuario FROM solicitacao_descarte WHERE id = ?",
                (solicitacao_id,),
            ).fetchone()
            self.conn.execute("""
                UPDATE solicitacao_descarte SET despacho_esgotado_em = ?
                WHERE id = ?
            """, (agora, solicitacao_id))
            self.conn.execute("""
                INSERT INTO solicitacao_ocorrencia
                    (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                VALUES (?, ?, 'REDESPACHO_ESGOTADO', ?, 'sistema', ?, ?, ?)
            """, (
                str(uuid.uuid4()), solicitacao_id, autor_id, (motivo or '')[:500],
                json.dumps({'tentativa': tentativa}, sort_keys=True), agora,
            ))
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (solicitacao_id, ts, f'Redespacho esgotado: {motivo}'))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('REDESPACHO_ESGOTADO', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps({'tentativa': tentativa}, sort_keys=True),
                agora,
            ))
            self._notificar_admins_interno(
                f'Alerta operacional: coleta #{solicitacao_id[:8]} esgotou redespachos automáticos após desistência.',
                f'solicitacao:{solicitacao_id}:redespacho_esgotado:{tentativa}',
                agora,
            )
            if sol:
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    sol['id_usuario'], ts,
                    'Não encontramos outra empresa disponível automaticamente após a desistência. Nossa equipe já foi acionada para ajudar na sua coleta.',
                    f'solicitacao:{solicitacao_id}:redespacho_esgotado:cidadao:{tentativa}',
                ))

    def cancelar_solicitacao_atomico(
        self,
        solicitacao_id: str,
        autor_id: str,
        autor_tipo: str,
        motivo: str = '',
        agora: str | None = None,
    ) -> dict:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')
        motivo_limpo = (motivo or '').strip()[:500]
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
            estado = str(sol['estado'] or '').upper()
            if autor_tipo == 'administrador':
                if not motivo_limpo:
                    raise ValueError('Informe a justificativa administrativa para cancelar.')
                if estado in ('RECICLADO', 'REUTILIZADO', 'DESCARTADO', 'CANCELADO'):
                    raise ValueError('Não é possível cancelar uma solicitação já finalizada.')
                tipo_oc = 'CANCELAMENTO_ADMIN'
            elif autor_tipo == 'cidadao':
                if sol['id_usuario'] != autor_id:
                    raise PermissionError('Você não tem permissão para cancelar esta solicitação.')
                if estado not in ('SOLICITADO', 'BUSCANDO_EMPRESA'):
                    raise ValueError('Cancelamento permitido apenas antes da coleta ser realizada.')
                tipo_oc = 'CANCELAMENTO_CIDADAO'
            else:
                raise PermissionError('Perfil sem permissão para cancelar esta solicitação.')

            peso_liberado = 0.0
            if sol['id_ponto_coleta']:
                peso_liberado = self._peso_solicitacao_interno(solicitacao_id)
                if peso_liberado > 0:
                    self.conn.execute("""
                        UPDATE ponto_coleta
                        SET ocupacao_atual_kg = MAX(0.0, COALESCE(ocupacao_atual_kg, 0.0) - ?)
                        WHERE id = ?
                    """, (peso_liberado, sol['id_ponto_coleta']))

            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET estado = 'CANCELADO',
                    motivo_cancelamento = ?,
                    cancelado_por = ?,
                    cancelado_em = ?,
                    despacho_esgotado_em = NULL
                WHERE id = ?
            """, (motivo_limpo or None, autor_id, agora_iso, solicitacao_id))
            self.conn.execute("""
                UPDATE oferta_coleta SET status = 'CANCELADA', respondida_em = ?
                WHERE solicitacao_id = ? AND status IN ('AGUARDANDO', 'ATIVA')
            """, (agora_iso, solicitacao_id))
            self.conn.execute("""
                UPDATE conversa_solicitacao SET encerrada_em = COALESCE(encerrada_em, ?)
                WHERE solicitacao_id = ?
            """, (agora_iso, solicitacao_id))
            msg_hist = (
                f'Solicitação cancelada ({autor_tipo})'
                + (f': {motivo_limpo}' if motivo_limpo else '.')
            )
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (solicitacao_id, ts, msg_hist))
            self.conn.execute("""
                INSERT INTO solicitacao_ocorrencia
                    (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                str(uuid.uuid4()), solicitacao_id, tipo_oc, autor_id, autor_tipo,
                motivo_limpo,
                json.dumps(
                    {'estado_anterior': estado, 'peso_liberado_kg': peso_liberado},
                    sort_keys=True,
                ),
                agora_iso,
            ))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES (?, ?, ?, ?)
            """, (
                tipo_oc, solicitacao_id,
                json.dumps({'autor_id': autor_id, 'estado_anterior': estado}, sort_keys=True),
                agora_iso,
            ))
            empresa_id = sol['empresa_efetiva_id']
            if empresa_id and autor_id != empresa_id:
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    empresa_id, ts,
                    f'A coleta #{solicitacao_id[:8]} foi cancelada'
                    + (f' ({motivo_limpo}).' if motivo_limpo else '.'),
                    f'solicitacao:{solicitacao_id}:cancelada:empresa',
                ))
            if autor_tipo == 'administrador' and sol['id_usuario'] != autor_id:
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    sol['id_usuario'], ts,
                    f'Sua solicitação #{solicitacao_id[:8]} foi cancelada pela administração: {motivo_limpo}.',
                    f'solicitacao:{solicitacao_id}:cancelada:cidadao',
                ))
            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'estado': 'Cancelado',
                'motivo': motivo_limpo,
                'peso_liberado_kg': peso_liberado,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def desistir_coleta_empresa_atomico(
        self,
        solicitacao_id: str,
        empresa_id: str,
        motivo: str,
        agora: str | None = None,
        limite_redespachos: int = 2,
    ) -> dict:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')
        motivo_limpo = (motivo or '').strip()[:500]
        if not motivo_limpo:
            raise ValueError('Informe o motivo da desistência da coleta.')
        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            sol = self.conn.execute("""
                SELECT sd.*, pc.id_empresa AS ponto_empresa_id
                FROM solicitacao_descarte sd
                LEFT JOIN ponto_coleta pc ON pc.id = sd.id_ponto_coleta
                WHERE sd.id = ?
            """, (solicitacao_id,)).fetchone()
            if not sol:
                raise LookupError('Solicitação não encontrada.')
            empresa_atribuida = sol['empresa_responsavel_id'] or sol['ponto_empresa_id']
            if empresa_atribuida != empresa_id:
                raise PermissionError('Esta solicitação não está atribuída à sua empresa.')
            estado = str(sol['estado'] or '').upper()
            if estado != 'SOLICITADO':
                raise ValueError('Desistência permitida apenas antes da coleta ser confirmada.')

            try:
                desistentes = json.loads(sol['empresas_desistentes_json'] or '[]')
                if not isinstance(desistentes, list):
                    desistentes = []
            except (ValueError, TypeError):
                desistentes = []
            if empresa_id not in desistentes:
                desistentes.append(empresa_id)

            redespachos_atual = int(sol['redespachos_count'] or 0)
            tipo_coleta = (sol['tipo_coleta'] or 'ponto').lower()
            deve_redespachar = False
            status_redespacho = 'cancelado_ponto'

            if tipo_coleta == 'domiciliar':
                pode_redespachar = redespachos_atual < limite_redespachos
                novo_count = redespachos_atual + 1 if pode_redespachar else redespachos_atual
                self.conn.execute("""
                    UPDATE solicitacao_descarte
                    SET empresa_responsavel_id = NULL,
                        base_operacional_id = NULL,
                        atribuida_em = NULL,
                        estado = 'BUSCANDO_EMPRESA',
                        versao_atribuicao = COALESCE(versao_atribuicao, 0) + 1,
                        redespachos_count = ?,
                        empresas_desistentes_json = ?,
                        despacho_esgotado_em = ?
                    WHERE id = ?
                """, (
                    novo_count,
                    json.dumps(desistentes),
                    None if pode_redespachar else agora_iso,
                    solicitacao_id,
                ))
                self.conn.execute("""
                    UPDATE oferta_coleta
                    SET status = 'RECUSADA',
                        respondida_em = ?,
                        motivo_recusa = ?
                    WHERE solicitacao_id = ? AND empresa_id = ? AND status = 'ACEITA'
                """, (
                    agora_iso,
                    f'Desistência pós-aceite: {motivo_limpo}'[:500],
                    solicitacao_id,
                    empresa_id,
                ))
                self.conn.execute("""
                    UPDATE agendamento_coleta
                    SET status = 'AGUARDANDO_AGENDAMENTO',
                        inicio_confirmado = NULL,
                        fim_confirmado = NULL,
                        proposta_inicio = NULL,
                        proposta_fim = NULL,
                        proposta_por = NULL,
                        versao = versao + 1,
                        atualizado_em = ?
                    WHERE solicitacao_id = ?
                """, (agora_iso, solicitacao_id))
                self.conn.execute("""
                    UPDATE conversa_solicitacao SET encerrada_em = ?
                    WHERE solicitacao_id = ?
                """, (agora_iso, solicitacao_id))
                deve_redespachar = pode_redespachar
                status_redespacho = 'redespachando' if pode_redespachar else 'limite_atingido'
                redespachos_atual = novo_count
            else:
                peso = self._peso_solicitacao_interno(solicitacao_id)
                if sol['id_ponto_coleta'] and peso > 0:
                    self.conn.execute("""
                        UPDATE ponto_coleta
                        SET ocupacao_atual_kg = MAX(0.0, COALESCE(ocupacao_atual_kg, 0.0) - ?)
                        WHERE id = ?
                    """, (peso, sol['id_ponto_coleta']))
                self.conn.execute("""
                    UPDATE solicitacao_descarte
                    SET estado = 'CANCELADO',
                        motivo_cancelamento = ?,
                        cancelado_por = ?,
                        cancelado_em = ?,
                        empresas_desistentes_json = ?
                    WHERE id = ?
                """, (
                    motivo_limpo, empresa_id, agora_iso,
                    json.dumps(desistentes), solicitacao_id,
                ))
                self.conn.execute("""
                    UPDATE conversa_solicitacao SET encerrada_em = COALESCE(encerrada_em, ?)
                    WHERE solicitacao_id = ?
                """, (agora_iso, solicitacao_id))

            self.conn.execute("""
                INSERT INTO solicitacao_ocorrencia
                    (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                VALUES (?, ?, 'DESISTENCIA_EMPRESA', ?, 'empresa', ?, ?, ?)
            """, (
                str(uuid.uuid4()), solicitacao_id, empresa_id, motivo_limpo,
                json.dumps({
                    'tipo_coleta': tipo_coleta,
                    'redespachos_count': redespachos_atual,
                    'deve_redespachar': deve_redespachar,
                }, sort_keys=True),
                agora_iso,
            ))
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (solicitacao_id, ts, f'Empresa desistiu da coleta: {motivo_limpo}'))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('DESISTENCIA_EMPRESA', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps({'empresa_id': empresa_id, 'motivo': motivo_limpo}, sort_keys=True),
                agora_iso,
            ))

            if tipo_coleta == 'domiciliar' and not deve_redespachar:
                self.conn.execute("""
                    INSERT INTO solicitacao_ocorrencia
                        (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                    VALUES (?, ?, 'REDESPACHO_ESGOTADO', ?, 'sistema', ?, ?, ?)
                """, (
                    str(uuid.uuid4()), solicitacao_id, empresa_id,
                    f'Limite de {limite_redespachos} redespachos automáticos atingido.',
                    json.dumps({'redespachos_count': redespachos_atual}, sort_keys=True),
                    agora_iso,
                ))
                self._notificar_admins_interno(
                    f'Alerta operacional: coleta #{solicitacao_id[:8]} atingiu o limite de redespachos após desistência.',
                    f'solicitacao:{solicitacao_id}:redespacho_limite:{redespachos_atual}',
                    agora_iso,
                )
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    sol['id_usuario'], ts,
                    'A empresa desistiu da coleta e atingimos o limite de redespacho automático. Nossa equipe administrativa já foi alertada.',
                    f'solicitacao:{solicitacao_id}:desistencia_limite:{len(desistentes)}',
                ))
            else:
                msg_cidadao = (
                    'A empresa precisou desistir da coleta. Estamos buscando automaticamente uma nova empresa para atender você.'
                    if tipo_coleta == 'domiciliar'
                    else f'A empresa cancelou o recebimento no ponto de coleta: {motivo_limpo}.'
                )
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    sol['id_usuario'], ts, msg_cidadao,
                    f'solicitacao:{solicitacao_id}:desistencia:{len(desistentes)}',
                ))

            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'estado': 'Buscando Empresa' if tipo_coleta == 'domiciliar' else 'Cancelado',
                'motivo': motivo_limpo,
                'deve_redespachar': deve_redespachar,
                'status_redespacho': status_redespacho,
                'redespachos_count': redespachos_atual,
                'empresas_desistentes': desistentes,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def registrar_noshow_atomico(
        self,
        solicitacao_id: str,
        autor_id: str,
        autor_tipo: str,
        motivo: str,
        agora: str | None = None,
    ) -> dict:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')
        motivo_limpo = (motivo or '').strip()[:500]
        if not motivo_limpo:
            raise ValueError('Informe o motivo da ausência (no-show).')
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
            empresa_id = sol['empresa_efetiva_id']
            if autor_tipo != 'administrador' and autor_id not in (sol['id_usuario'], empresa_id):
                raise PermissionError('Você não participa desta coleta.')
            estado = str(sol['estado'] or '').upper()
            if estado != 'SOLICITADO':
                raise ValueError('Registro de ausência permitido apenas para coletas agendadas antes da retirada.')

            novo_total = int(sol['noshow_count'] or 0) + 1
            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET noshow_count = ?,
                    ultimo_noshow_em = ?,
                    ultimo_noshow_motivo = ?,
                    ultimo_noshow_por = ?
                WHERE id = ?
            """, (novo_total, agora_iso, motivo_limpo, autor_id, solicitacao_id))
            self.conn.execute("""
                UPDATE agendamento_coleta
                SET status = 'AGUARDANDO_AGENDAMENTO',
                    inicio_confirmado = NULL,
                    fim_confirmado = NULL,
                    proposta_inicio = NULL,
                    proposta_fim = NULL,
                    proposta_por = NULL,
                    versao = versao + 1,
                    atualizado_em = ?
                WHERE solicitacao_id = ?
            """, (agora_iso, solicitacao_id))
            self.conn.execute("""
                INSERT INTO solicitacao_ocorrencia
                    (id, solicitacao_id, tipo, autor_id, autor_tipo, motivo, detalhes_json, criado_em)
                VALUES (?, ?, 'NO_SHOW', ?, ?, ?, ?, ?)
            """, (
                str(uuid.uuid4()), solicitacao_id, autor_id, autor_tipo, motivo_limpo,
                json.dumps({'noshow_count': novo_total}, sort_keys=True), agora_iso,
            ))
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (
                solicitacao_id, ts,
                f'Tentativa frustrada / ausência registrada ({autor_tipo}): {motivo_limpo}',
            ))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('NO_SHOW', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps(
                    {'autor_id': autor_id, 'autor_tipo': autor_tipo, 'noshow_count': novo_total},
                    sort_keys=True,
                ),
                agora_iso,
            ))
            destinatario = empresa_id if autor_id == sol['id_usuario'] else sol['id_usuario']
            if destinatario:
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    destinatario, ts,
                    f'Foi registrada ausência na janela da coleta #{solicitacao_id[:8]} ({motivo_limpo}). Você pode propor um novo horário ou cancelar.',
                    f'solicitacao:{solicitacao_id}:noshow:{novo_total}',
                ))
            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'noshow_count': novo_total,
                'motivo': motivo_limpo,
                'reagendamento_liberado': True,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def buscar_ocorrencias_solicitacao(self, solicitacao_id: str):
        return self.conn.execute("""
            SELECT o.*, u.nome AS autor_nome
            FROM solicitacao_ocorrencia o
            LEFT JOIN usuario u ON u.id = o.autor_id
            WHERE o.solicitacao_id = ?
            ORDER BY o.criado_em DESC, o.id DESC
        """, (solicitacao_id,)).fetchall()
