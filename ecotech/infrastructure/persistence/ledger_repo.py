"""Mixin SQLite para ledger financeiro (Decimal/centavos), EcoPoints permanentes e ciclo de saques Pix (0.1a)."""

from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP


def reais_para_centavos(valor) -> int:
    """Converte valor em R$ para centavos inteiros com arredondamento financeiro exato."""
    try:
        dec = Decimal(str(valor).replace(',', '.').strip())
    except (InvalidOperation, ValueError, AttributeError) as exc:
        raise ValueError('Valor monetário inválido.') from exc
    if not dec.is_finite() or dec.copy_abs() >= Decimal('1e16'):
        raise ValueError('Valor monetário inválido.')
    return int((dec * Decimal('100')).quantize(Decimal('1'), rounding=ROUND_HALF_UP))


def centavos_para_reais(centavos: int) -> float:
    return float((Decimal(int(centavos)) / Decimal('100')).quantize(Decimal('0.01')))


class LedgerFinanceiroRepoMixin:
    """Ledger imutável financeiro (centavos) + EcoPoints XP permanente + gestão de saques Pix."""

    PISO_FINANCEIRO_CENTAVOS = 2500  # R$ 25,00 (abaixo = apenas EcoPoints)
    MINIMO_DOMICILIAR_KG = 3.0
    MINIMO_DOMICILIAR_CENTAVOS = 3000  # R$ 30,00

    @classmethod
    def validar_minimo_domiciliar(
        cls, peso_kg: float, valor_estimado_reais: float
    ) -> tuple[bool, str]:
        peso = float(peso_kg or 0.0)
        valor_c = reais_para_centavos(valor_estimado_reais or 0)
        if peso >= cls.MINIMO_DOMICILIAR_KG or valor_c >= cls.MINIMO_DOMICILIAR_CENTAVOS:
            return True, ''
        return (
            False,
            f'Coleta domiciliar exige ao menos {cls.MINIMO_DOMICILIAR_KG:g} kg '
            f'ou R$ {centavos_para_reais(cls.MINIMO_DOMICILIAR_CENTAVOS):.2f} estimados. '
            'Para itens menores, utilize um Ponto de Coleta ou adicione mais itens.',
        )

    @classmethod
    def credito_coleta_centavos(cls, valor, percentual=Decimal('0.10')):
        total = reais_para_centavos(valor)
        if total < cls.PISO_FINANCEIRO_CENTAVOS:
            return 0
        return int((Decimal(total) * percentual).quantize(Decimal('1'), rounding=ROUND_HALF_UP))

    def registrar_credito_coleta_ledger(
        self,
        usuario_id: str,
        solicitacao_id: str,
        valor_avaliado_reais: float,
        peso_kg: float,
        bonus_pontos: int = 0,
        percentual_cidadao: Decimal = Decimal('0.10'),
        agora: str | None = None,
    ) -> dict:
        """Registra crédito pendente no ledger financeiro (>= R$ 25) e EcoPoints permanentes."""
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        credito_c = self.credito_coleta_centavos(valor_avaliado_reais, percentual_cidadao)
        apenas_ecopoints = credito_c == 0
        ecopoints = max(10, int(round(float(peso_kg or 0.0) * 10)) + 10) + max(0, int(bonus_pontos or 0))

        with self.transacao_imediata():
            ja_pontos = self.conn.execute(
                "SELECT 1 FROM transacao_pontos WHERE solicitacao_id = ? LIMIT 1",
                (solicitacao_id,),
            ).fetchone()
            if not ja_pontos:
                self.conn.execute("""
                    INSERT INTO transacao_pontos
                        (id, usuario_id, solicitacao_id, pontos, motivo, criado_em)
                    VALUES (?, ?, ?, ?, ?, ?)
                """, (
                    str(uuid.uuid4()), usuario_id, solicitacao_id, ecopoints,
                    'EcoPoints por coleta concluída (XP permanente)', agora_iso,
                ))
            ja_fin = self.conn.execute(
                "SELECT 1 FROM lancamento_financeiro "
                "WHERE solicitacao_id = ? AND tipo = 'CREDITO_PENDENTE' LIMIT 1",
                (solicitacao_id,),
            ).fetchone()
            if not ja_fin and credito_c > 0:
                self.conn.execute("""
                    INSERT INTO lancamento_financeiro (
                        id, usuario_id, solicitacao_id, saque_id, tipo,
                        valor_centavos, status, descricao, criado_em
                    ) VALUES (?, ?, ?, NULL, 'CREDITO_PENDENTE', ?, 'pendente', ?, ?)
                """, (
                    str(uuid.uuid4()), usuario_id, solicitacao_id, credito_c,
                    f'Incentivo financeiro pendente de liquidação da empresa (coleta #{solicitacao_id[:8]})',
                    agora_iso,
                ))
            return {
                'solicitacao_id': solicitacao_id,
                'apenas_ecopoints': apenas_ecopoints,
                'credito_centavos': credito_c,
                'credito_reais': centavos_para_reais(credito_c),
                'ecopoints_creditados': ecopoints,
            }

    def liquidar_repasse_coleta(
        self,
        solicitacao_id: str,
        operador_id: str,
        agora: str | None = None,
    ) -> dict:
        """Confirma o repasse da empresa, migrando saldo_pendente -> saldo_disponivel no ledger."""
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')
        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            pendente = self.conn.execute("""
                SELECT usuario_id, SUM(valor_centavos) AS valor_centavos
                FROM lancamento_financeiro
                WHERE solicitacao_id = ? AND status = 'pendente'
                GROUP BY usuario_id
            """, (solicitacao_id,)).fetchone()
            if not pendente:
                raise LookupError('Não há crédito pendente de repasse para esta solicitação.')
            ja_liberado = self.conn.execute("""
                SELECT valor_centavos FROM lancamento_financeiro
                WHERE solicitacao_id = ? AND tipo = 'LIBERACAO_REPASSE' LIMIT 1
            """, (solicitacao_id,)).fetchone()
            if ja_liberado:
                self.conn.commit()
                return {
                    'solicitacao_id': solicitacao_id,
                    'valor_centavos': int(ja_liberado['valor_centavos']),
                    'valor_reais': centavos_para_reais(int(ja_liberado['valor_centavos'])),
                    'repetido': True,
                }
            valor_c = int(pendente['valor_centavos'])
            if valor_c <= 0:
                raise LookupError('Não há crédito pendente de repasse para esta solicitação.')
            self.conn.execute("""
                INSERT INTO lancamento_financeiro (
                    id, usuario_id, solicitacao_id, saque_id, tipo,
                    valor_centavos, status, descricao, criado_em
                ) VALUES (?, ?, ?, NULL, 'LIBERACAO_REPASSE', ?, 'disponivel', ?, ?)
            """, (
                str(uuid.uuid4()), pendente['usuario_id'], solicitacao_id, valor_c,
                f'Repasse liquidado por {operador_id} — saldo disponível para saque Pix',
                agora_iso,
            ))
            self.conn.execute("""
                INSERT OR IGNORE INTO notificacao
                    (id_usuario, timestamp, mensagem, chave_idempotencia)
                VALUES (?, ?, ?, ?)
            """, (
                pendente['usuario_id'], ts,
                f'R$ {centavos_para_reais(valor_c):.2f} da coleta #{solicitacao_id[:8]} '
                'foram liberados para saque Pix na sua carteira!',
                f'solicitacao:{solicitacao_id}:repasse_liquidado',
            ))
            self.conn.commit()
            return {
                'solicitacao_id': solicitacao_id,
                'valor_centavos': valor_c,
                'valor_reais': centavos_para_reais(valor_c),
                'repetido': False,
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def registrar_ajuste_override_ledger(
        self,
        usuario_id: str,
        solicitacao_id: str,
        delta_centavos: int,
        descricao: str,
        agora: str | None = None,
    ) -> None:
        if delta_centavos == 0:
            return
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        with self.transacao_imediata():
            liquidado = self.conn.execute(
                "SELECT 1 FROM lancamento_financeiro "
                "WHERE solicitacao_id = ? AND tipo = 'LIBERACAO_REPASSE'",
                (solicitacao_id,),
            ).fetchone()
            status = 'disponivel' if liquidado else 'pendente'
            self.conn.execute("""
                INSERT INTO lancamento_financeiro (
                    id, usuario_id, solicitacao_id, saque_id, tipo,
                    valor_centavos, status, descricao, criado_em
                ) VALUES (?, ?, ?, NULL, 'AJUSTE_OVERRIDE', ?, ?, ?, ?)
            """, (
                str(uuid.uuid4()), usuario_id, solicitacao_id, int(delta_centavos), status,
                (descricao or 'Ajuste de override aprovado/rejeitado')[:400],
                agora_iso,
            ))

    def obter_resumo_ledger_cidadao(self, usuario_id: str) -> dict:
        rows = self.conn.execute(
            "SELECT tipo, valor_centavos, status, saque_id FROM lancamento_financeiro WHERE usuario_id = ?",
            (usuario_id,),
        ).fetchall()
        # Um pagamento ou estorno antigo sem reserva não altera os demais saques.
        reservas = {
            (r['saque_id'], r['valor_centavos']) for r in rows
            if r['tipo'] == 'RESERVA_SAQUE' and r['saque_id']
        }
        pendente_bruto = 0
        liberado_total = 0
        ajustes = 0
        reservado = 0
        pago = 0
        estornado = 0
        doado = 0
        for r in rows:
            tipo = r['tipo']
            val = int(r['valor_centavos'] or 0)
            if tipo == 'CREDITO_PENDENTE':
                pendente_bruto += val
            elif tipo == 'LIBERACAO_REPASSE':
                liberado_total += val
            elif tipo == 'AJUSTE_OVERRIDE':
                if r['status'] == 'pendente':
                    pendente_bruto += val
                else:
                    ajustes += val
            elif tipo == 'RESERVA_SAQUE':
                reservado += val
            elif tipo in ('SAQUE_PAGO', 'ESTORNO_SAQUE'):
                chave = (r['saque_id'], val)
                if chave not in reservas:
                    continue
                reservas.remove(chave)
                if tipo == 'SAQUE_PAGO':
                    pago += val
                else:
                    estornado += val
            elif tipo == 'DOACAO_CAUSA':
                doado += val

        saldo_pendente_c = max(0, pendente_bruto - liberado_total)
        saldo_disponivel_c = max(0, liberado_total + ajustes - reservado + estornado - doado)
        saldo_reservado_c = max(0, reservado - pago - estornado)

        pontos_row = self.conn.execute(
            "SELECT COALESCE(SUM(pontos), 0) AS total FROM transacao_pontos WHERE usuario_id = ?",
            (usuario_id,),
        ).fetchone()
        ecopoints_ledger = int(pontos_row['total'] or 0) if pontos_row else 0

        return {
            'tem_lancamentos': len(rows) > 0,
            'saldo_pendente_centavos': saldo_pendente_c,
            'saldo_pendente': centavos_para_reais(saldo_pendente_c),
            'saldo_disponivel_centavos': saldo_disponivel_c,
            'saldo_disponivel': centavos_para_reais(saldo_disponivel_c),
            'saldo_reservado_centavos': saldo_reservado_c,
            'saldo_reservado': centavos_para_reais(saldo_reservado_c),
            'ecopoints_ledger': ecopoints_ledger,
        }

    def atualizar_dados_saque_pix(
        self, saque_id: str, usuario_id: str, chave_pix: str, valor_reais: float
    ) -> None:
        valor_c = reais_para_centavos(valor_reais)
        agora_iso = datetime.now().isoformat(timespec='seconds')
        with self.transacao_imediata():
            alteracao = self.conn.execute("""
                UPDATE saque
                SET chave_pix = ?, valor_centavos = ?, atualizado_em = ?
                WHERE id = ? AND id_usuario = ?
            """, ((chave_pix or '').strip()[:140], valor_c, agora_iso, saque_id, usuario_id))
            if not alteracao.rowcount:
                raise LookupError('Saque não encontrado.')
            ja_reserva = self.conn.execute(
                "SELECT 1 FROM lancamento_financeiro WHERE saque_id = ? AND tipo = 'RESERVA_SAQUE' LIMIT 1",
                (saque_id,),
            ).fetchone()
            if not ja_reserva and valor_c > 0:
                self.conn.execute("""
                    INSERT INTO lancamento_financeiro (
                        id, usuario_id, solicitacao_id, saque_id, tipo,
                        valor_centavos, status, descricao, criado_em
                    ) VALUES (?, ?, NULL, ?, 'RESERVA_SAQUE', ?, 'reservado', ?, ?)
                """, (
                    str(uuid.uuid4()), usuario_id, saque_id, valor_c,
                    f'Reserva de saque Pix #{saque_id}', agora_iso,
                ))

    def atualizar_status_saque_admin(
        self,
        saque_id: str,
        admin_id: str,
        acao: str,
        protocolo: str = '',
        motivo: str = '',
        agora: str | None = None,
    ) -> dict:
        acao_norm = (acao or '').strip().lower()
        if acao_norm not in ('analisar', 'pagar', 'estornar'):
            raise ValueError("Ação de saque deve ser 'analisar', 'pagar' ou 'estornar'.")
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        ts = datetime.fromisoformat(agora_iso).strftime('%d/%m/%Y %H:%M:%S')
        protocolo_limpo = (protocolo or '').strip()[:120]
        motivo_limpo = (motivo or '').strip()[:400]

        self.conn.commit()
        try:
            self.conn.execute("BEGIN IMMEDIATE")
            saque = self.conn.execute(
                "SELECT * FROM saque WHERE id = ?", (saque_id,)
            ).fetchone()
            if not saque:
                raise LookupError('Saque não encontrado.')
            status_atual = str(saque['status'] or 'pendente').lower()
            if status_atual in ('pago', 'concluido', 'estornado', 'cancelado'):
                raise ValueError(f'Saque já finalizado com status "{status_atual}".')

            valor_c = int(saque['valor_centavos'] or 0) or reais_para_centavos(saque['valor'])

            reserva = self.conn.execute("""
                SELECT valor_centavos FROM lancamento_financeiro
                WHERE saque_id = ? AND usuario_id = ? AND tipo = 'RESERVA_SAQUE'
            """, (saque_id, saque['id_usuario'])).fetchone()
            if reserva and int(reserva['valor_centavos']) != valor_c:
                raise ValueError('O valor do saque diverge da reserva financeira.')
            if acao_norm == 'pagar' and not reserva:
                raise ValueError('Saque sem reserva financeira para pagamento.')

            if acao_norm == 'analisar':
                novo_status = 'em_analise'
                self.conn.execute("""
                    UPDATE saque
                    SET status = 'em_analise', atualizado_em = ?, atualizado_por = ?
                    WHERE id = ?
                """, (agora_iso, admin_id, saque_id))
            elif acao_norm == 'pagar':
                if not protocolo_limpo:
                    raise ValueError('Informe o protocolo/comprovante do pagamento Pix.')
                novo_status = 'pago'
                self.conn.execute("""
                    UPDATE saque
                    SET status = 'pago',
                        comprovante_protocolo = ?,
                        atualizado_em = ?,
                        atualizado_por = ?
                    WHERE id = ?
                """, (protocolo_limpo, agora_iso, admin_id, saque_id))
                self.conn.execute("""
                    INSERT INTO lancamento_financeiro (
                        id, usuario_id, solicitacao_id, saque_id, tipo,
                        valor_centavos, status, descricao, criado_em
                    ) VALUES (?, ?, NULL, ?, 'SAQUE_PAGO', ?, 'liquidado', ?, ?)
                """, (
                    str(uuid.uuid4()), saque['id_usuario'], saque_id, valor_c,
                    f'Saque Pix pago — protocolo {protocolo_limpo}', agora_iso,
                ))
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    saque['id_usuario'], ts,
                    f'Seu saque de R$ {centavos_para_reais(valor_c):.2f} foi pago! '
                    f'Protocolo: {protocolo_limpo}.',
                    f'saque:{saque_id}:pago',
                ))
            else:
                if not motivo_limpo:
                    raise ValueError('Informe o motivo do estorno/cancelamento do saque.')
                novo_status = 'estornado'
                self.conn.execute("""
                    UPDATE saque
                    SET status = 'estornado',
                        motivo_rejeicao = ?,
                        atualizado_em = ?,
                        atualizado_por = ?
                    WHERE id = ?
                """, (motivo_limpo, agora_iso, admin_id, saque_id))
                if reserva:
                    self.conn.execute("""
                        INSERT INTO lancamento_financeiro (
                            id, usuario_id, solicitacao_id, saque_id, tipo,
                            valor_centavos, status, descricao, criado_em
                        ) VALUES (?, ?, NULL, ?, 'ESTORNO_SAQUE', ?, 'estornado', ?, ?)
                    """, (
                        str(uuid.uuid4()), saque['id_usuario'], saque_id, valor_c,
                        f'Estorno de saque #{saque_id}: {motivo_limpo}', agora_iso,
                    ))
                retorno = ' O valor retornou ao seu saldo.' if reserva else ''
                self.conn.execute("""
                    INSERT OR IGNORE INTO notificacao
                        (id_usuario, timestamp, mensagem, chave_idempotencia)
                    VALUES (?, ?, ?, ?)
                """, (
                    saque['id_usuario'], ts,
                    f'Seu saque de R$ {centavos_para_reais(valor_c):.2f} foi estornado '
                    f'({motivo_limpo}).{retorno}',
                    f'saque:{saque_id}:estornado',
                ))

            self.conn.commit()
            return {
                'id': saque_id,
                'status': novo_status,
                'valor': centavos_para_reais(valor_c),
                'comprovante_protocolo': protocolo_limpo or saque['comprovante_protocolo'],
                'motivo_rejeicao': motivo_limpo or saque['motivo_rejeicao'],
            }
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def listar_saques_admin(self, status: str | None = None):
        iso_data = self._expr_iso_data('s.data')
        ord_expr = (
            f"REPLACE(COALESCE(NULLIF(TRIM(s.criado_em), ''), "
            f"{iso_data} || CASE WHEN TRIM(COALESCE(s.hora, '')) != '' "
            f"THEN ' ' || TRIM(s.hora) ELSE '' END), 'T', ' ')"
        )
        if status:
            return self.conn.execute(f"""
                SELECT s.*, u.nome AS usuario_nome, u.email AS usuario_email
                FROM saque s
                JOIN usuario u ON u.id = s.id_usuario
                WHERE LOWER(s.status) = ?
                ORDER BY {ord_expr} DESC, s.rowid DESC
            """, (status.strip().lower(),)).fetchall()
        return self.conn.execute(f"""
            SELECT s.*, u.nome AS usuario_nome, u.email AS usuario_email
            FROM saque s
            JOIN usuario u ON u.id = s.id_usuario
            ORDER BY {ord_expr} DESC, s.rowid DESC
        """).fetchall()
