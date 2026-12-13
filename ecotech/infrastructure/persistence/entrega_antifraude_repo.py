"""Mixin SQLite para comprovação antifraude na entrega (QR Code + foto obrigatória, regra 0.2)."""

from __future__ import annotations

import hashlib
import hmac
import json
import secrets
from datetime import datetime, timedelta


class AntifraudeEntregaRepoMixin:
    """Geração/validação de QR Code vinculado à janela e confirmação bilateral com foto."""

    MARGEM_JANELA_ENTREGA_MINUTOS = 30
    _ALFABETO_CONTINGENCIA = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'

    @classmethod
    def _gerar_codigo_curto(cls) -> str:
        corpo = ''.join(secrets.choice(cls._ALFABETO_CONTINGENCIA) for _ in range(6))
        return f'ECO-{corpo}'

    @staticmethod
    def _normalizar_codigo(valor: str) -> str:
        return ''.join(ch for ch in str(valor or '').upper() if ch.isalnum())

    @staticmethod
    def _assinar_token(solicitacao_id: str, codigo: str, segredo: str) -> str:
        msg = f'{solicitacao_id}:{codigo}'.encode('utf-8')
        digest = hmac.new(segredo.encode('utf-8'), msg, hashlib.sha256).hexdigest()[:20]
        return f'ECOTECH:{solicitacao_id[:8]}:{codigo}:{digest}'

    def _janela_efetiva_solicitacao(self, solicitacao_id: str) -> tuple[datetime | None, datetime | None]:
        ag = self.conn.execute(
            "SELECT inicio_confirmado, fim_confirmado, janela_inicio, janela_fim "
            "FROM agendamento_coleta WHERE solicitacao_id = ?",
            (solicitacao_id,),
        ).fetchone()
        if ag:
            ini_raw = ag['inicio_confirmado'] or ag['janela_inicio']
            fim_raw = ag['fim_confirmado'] or ag['janela_fim']
            try:
                return (
                    datetime.fromisoformat(str(ini_raw)) if ini_raw else None,
                    datetime.fromisoformat(str(fim_raw)) if fim_raw else None,
                )
            except (ValueError, TypeError):
                return None, None
        sol = self.conn.execute(
            "SELECT data_agendamento FROM solicitacao_descarte WHERE id = ?",
            (solicitacao_id,),
        ).fetchone()
        if sol and sol['data_agendamento']:
            try:
                ini = datetime.fromisoformat(str(sol['data_agendamento']))
                return ini, ini + timedelta(hours=2)
            except (ValueError, TypeError):
                return None, None
        return None, None

    def obter_ou_gerar_comprovante_entrega(
        self,
        solicitacao_id: str,
        segredo: str = 'ecotech-entrega-default',
        agora: str | None = None,
    ) -> dict:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        sol = self.conn.execute("""
            SELECT sd.id, sd.estado, sd.empresa_responsavel_id, sd.id_ponto_coleta,
                   sd.entrega_token_qr, sd.entrega_codigo_contingencia,
                   sd.entrega_token_gerado_em, sd.entrega_token_usado_em,
                   sd.confirmado_cidadao, sd.confirmado_empresa, sd.foto_entrega_id,
                   pc.id_empresa AS ponto_empresa_id
            FROM solicitacao_descarte sd
            LEFT JOIN ponto_coleta pc ON pc.id = sd.id_ponto_coleta
            WHERE sd.id = ?
        """, (solicitacao_id,)).fetchone()
        if not sol:
            raise LookupError('Solicitação não encontrada.')
        empresa_id = sol['empresa_responsavel_id'] or sol['ponto_empresa_id']
        if not empresa_id:
            raise ValueError('O QR Code é liberado somente após uma empresa aceitar a coleta.')
        estado = str(sol['estado'] or '').upper()
        if estado == 'CANCELADO':
            raise ValueError('Solicitação cancelada não possui código de entrega ativo.')

        token_qr = sol['entrega_token_qr']
        codigo = sol['entrega_codigo_contingencia']
        gerado_em = sol['entrega_token_gerado_em']
        if not token_qr or not codigo:
            codigo = self._gerar_codigo_curto()
            token_qr = self._assinar_token(solicitacao_id, codigo, segredo)
            gerado_em = agora_iso
            with self.conn:
                self.conn.execute("""
                    UPDATE solicitacao_descarte
                    SET entrega_token_qr = ?,
                        entrega_codigo_contingencia = ?,
                        entrega_token_gerado_em = ?
                    WHERE id = ? AND (entrega_token_qr IS NULL OR entrega_codigo_contingencia IS NULL)
                """, (token_qr, codigo, gerado_em, solicitacao_id))
                token_qr, codigo, gerado_em = self.conn.execute("""
                    SELECT entrega_token_qr, entrega_codigo_contingencia, entrega_token_gerado_em
                    FROM solicitacao_descarte WHERE id = ?
                """, (solicitacao_id,)).fetchone()

        ini, fim = self._janela_efetiva_solicitacao(solicitacao_id)
        margem = timedelta(minutes=self.MARGEM_JANELA_ENTREGA_MINUTOS)
        return {
            'solicitacao_id': solicitacao_id,
            'token_qr': token_qr,
            'codigo_contingencia': codigo,
            'gerado_em': gerado_em,
            'usado_em': sol['entrega_token_usado_em'],
            'valido_de': (ini - margem).isoformat(timespec='seconds') if ini else None,
            'valido_ate': (fim + margem).isoformat(timespec='seconds') if fim else None,
            'confirmado_cidadao': bool(sol['confirmado_cidadao']),
            'confirmado_empresa': bool(sol['confirmado_empresa']),
            'foto_entrega_id': sol['foto_entrega_id'],
        }

    def confirmar_entrega_antifraude(
        self,
        solicitacao_id: str,
        empresa_id: str,
        codigo_informado: str,
        foto_entrega_id: str | None,
        peso_aferido_kg: float | None = None,
        justificativa_peso: str = '',
        foto_peso_id: str | None = None,
        validar_janela: bool = True,
        agora: str | None = None,
    ) -> dict:
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        agora_dt = datetime.fromisoformat(agora_iso)
        ts = agora_dt.strftime('%d/%m/%Y %H:%M:%S')
        codigo_raw = str(codigo_informado or '').strip()
        if not codigo_raw.isascii():
            raise ValueError('Código de entrega inválido.')
        if not codigo_raw:
            raise ValueError('Leia o QR Code ou informe o código de contingência do cidadão.')
        if not foto_entrega_id:
            raise ValueError('É obrigatório anexar a foto do equipamento no ato da entrega.')

        with self.transacao_imediata():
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
                raise PermissionError('Esta solicitação não pertence à sua empresa.')
            if str(sol['estado'] or '').upper() != 'SOLICITADO':
                raise ValueError('A entrega só pode ser confirmada quando a solicitação está em Solicitado.')
            if sol['entrega_token_usado_em']:
                raise ValueError('O código de entrega desta solicitação já foi utilizado.')
            if not sol['entrega_token_qr'] or not sol['entrega_codigo_contingencia']:
                raise ValueError('Gere o QR Code de entrega antes de validar o recebimento.')

            self.validar_foto_da_solicitacao(solicitacao_id, foto_entrega_id)
            bate_qr = hmac.compare_digest(codigo_raw, str(sol['entrega_token_qr']))
            bate_curto = hmac.compare_digest(
                self._normalizar_codigo(codigo_raw),
                self._normalizar_codigo(str(sol['entrega_codigo_contingencia'])),
            )
            if not (bate_qr or bate_curto):
                raise ValueError('QR Code ou código de contingência inválido.')

            if validar_janela:
                ini, fim = self._janela_efetiva_solicitacao(solicitacao_id)
                if ini and fim:
                    margem = timedelta(minutes=self.MARGEM_JANELA_ENTREGA_MINUTOS)
                    if agora_dt < (ini - margem) or agora_dt > (fim + margem):
                        raise ValueError(
                            'Fora da janela operacional de entrega (±30 min do horário agendado).'
                        )

            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET estado = 'COLETADO',
                    confirmado_cidadao = 1,
                    confirmado_empresa = 1,
                    entrega_token_usado_em = ?,
                    foto_entrega_id = ?,
                    entrega_confirmada_em = ?,
                    entrega_confirmada_por = ?
                WHERE id = ?
            """, (agora_iso, foto_entrega_id, agora_iso, empresa_id, solicitacao_id))
            self.conn.execute("""
                INSERT INTO historico_rastreamento (id_solicitacao, timestamp, mensagem)
                VALUES (?, ?, ?)
            """, (
                solicitacao_id, ts,
                'Entrega confirmada bilateralmente (QR Code + foto do equipamento).',
            ))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('ENTREGA_CONFIRMADA_ANTIFRAUDE', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps({
                    'empresa_id': empresa_id,
                    'foto_entrega_id': foto_entrega_id,
                    'modo': 'qr' if bate_qr else 'codigo_contingencia',
                }, sort_keys=True),
                agora_iso,
            ))
            self.conn.execute("""
                INSERT OR IGNORE INTO notificacao
                    (id_usuario, timestamp, mensagem, chave_idempotencia)
                VALUES (?, ?, ?, ?)
            """, (
                sol['id_usuario'], ts,
                f'Entrega da coleta #{solicitacao_id[:8]} confirmada com QR Code e foto do equipamento.',
                f'solicitacao:{solicitacao_id}:entrega_confirmada',
            ))
            resultado_peso = None
            if peso_aferido_kg is not None:
                resultado_peso = self.registrar_pesagem_auditada(
                    solicitacao_id=solicitacao_id,
                    peso_aferido_kg=peso_aferido_kg,
                    autor_id=empresa_id,
                    autor_tipo='empresa',
                    justificativa=justificativa_peso,
                    foto_id=foto_peso_id or foto_entrega_id,
                    agora=agora_iso,
                )

        return {
            'solicitacao_id': solicitacao_id,
            'estado': 'Coletado',
            'confirmado_cidadao': True,
            'confirmado_empresa': True,
            'foto_entrega_id': foto_entrega_id,
            'confirmada_em': agora_iso,
            'pesagem': resultado_peso,
        }
