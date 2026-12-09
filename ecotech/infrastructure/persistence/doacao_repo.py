"""Persistência e regras contábeis de doações socioambientais integradas ao ledger."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from .ledger_repo import centavos_para_reais, reais_para_centavos

CAUSAS_DOACAO = (
    {
        'codigo': 'inclusao_digital',
        'titulo': 'Inclusão Digital em Escolas Públicas',
        'organizacao': 'Rede Conecta Escola',
        'descricao': 'Apoia o recondicionamento de computadores e laboratórios de informática para estudantes da rede pública.',
        'icone': 'laptop',
    },
    {
        'codigo': 'reflorestamento',
        'titulo': 'Reflorestamento Caatinga & Cerrado',
        'organizacao': 'Instituto Raízes do Cariri',
        'descricao': 'Financia o plantio e acompanhamento de mudas nativas em áreas degradadas e nascentes regionais.',
        'icone': 'trees',
    },
    {
        'codigo': 'cooperativas_catadores',
        'titulo': 'Cooperativas de Catadores e Recicladores',
        'organizacao': 'Fundo Recicla Solidário',
        'descricao': 'Destina recursos para EPIs, bancadas de triagem segura e fortalecimento da renda de catadores locais.',
        'icone': 'heart_handshake',
    },
    {
        'codigo': 'educacao_ambiental',
        'titulo': 'Educação Ambiental Comunitária',
        'organizacao': 'Projeto Circuito Limpo',
        'descricao': 'Promove oficinas gratuitas de logística reversa e descarte consciente em bairros e associações.',
        'icone': 'book_open',
    },
)

_CAUSAS_POR_CODIGO = {c['codigo']: c for c in CAUSAS_DOACAO}
MINIMO_DOACAO_CENTAVOS = 100  # R$ 1,00
BONUS_ECOPOINTS_POR_REAL = 5


class DoacaoRepoMixin:
    """Mixin SQLite para doações a causas socioambientais integradas ao ledger financeiro."""

    def buscar_total_doado_usuario_centavos(self, usuario_id: str) -> int:
        row = self.conn.execute(
            """
            SELECT COALESCE(SUM(valor_centavos), 0) AS total
            FROM doacao_causa
            WHERE usuario_id = ? AND status != 'cancelada'
            """,
            (usuario_id,),
        ).fetchone()
        return int(row['total'] or 0) if row else 0

    def buscar_total_doado_usuario(self, usuario_id: str) -> float:
        return centavos_para_reais(self.buscar_total_doado_usuario_centavos(usuario_id))

    def registrar_doacao_atomica(
        self,
        *,
        usuario_id: str,
        causa_codigo: str,
        valor_reais: float,
        taxa_reais_por_ponto: float = 0.01,
        origem: str = 'carteira',
        saque_id: str | None = None,
        id_cliente: str | None = None,
    ) -> dict:
        causa = _CAUSAS_POR_CODIGO.get(str(causa_codigo or '').strip())
        if not causa:
            raise ValueError('Selecione uma causa socioambiental válida.')

        valor_c = reais_para_centavos(valor_reais)
        if valor_c < MINIMO_DOACAO_CENTAVOS:
            raise ValueError('O valor mínimo para doação é R$ 1,00.')

        chave = str(id_cliente or '').strip() or None
        if chave and len(chave) > 100:
            raise ValueError('A chave de idempotência deve ter no máximo 100 caracteres.')

        origem_limpa = 'saque_pix' if origem == 'saque_pix' else 'carteira'
        agora = datetime.now(timezone.utc)
        agora_iso = agora.isoformat(timespec='seconds')
        ts_notif = agora.strftime('%d/%m/%Y %H:%M:%S')

        self.conn.commit()
        try:
            self.conn.execute('BEGIN IMMEDIATE')
            if chave:
                existente = self.conn.execute(
                    """
                    SELECT * FROM doacao_causa
                    WHERE usuario_id = ? AND id_cliente = ?
                    """,
                    (usuario_id, chave),
                ).fetchone()
                if existente:
                    if (
                        int(existente['valor_centavos']) != valor_c
                        or existente['causa_codigo'] != causa['codigo']
                    ):
                        raise ValueError(
                            'A chave de idempotência já foi usada com outra doação.'
                        )
                    self.conn.commit()
                    item = self._formatar_doacao(existente)
                    item['repetido'] = True
                    return item

            cidadao = self.conn.execute(
                'SELECT pontos FROM cidadao WHERE id_usuario = ?',
                (usuario_id,),
            ).fetchone()
            pontos = int(cidadao['pontos'] or 0) if cidadao else 0
            total_sacado = float(
                self.conn.execute(
                    "SELECT COALESCE(SUM(valor), 0.0) AS total FROM saque "
                    "WHERE id_usuario = ? AND LOWER(COALESCE(status, '')) NOT IN ('cancelado', 'estornado')",
                    (usuario_id,),
                ).fetchone()['total']
            )
            total_doado_c = int(
                self.conn.execute(
                    "SELECT COALESCE(SUM(valor_centavos), 0) AS total FROM doacao_causa "
                    "WHERE usuario_id = ? AND status != 'cancelada'",
                    (usuario_id,),
                ).fetchone()['total']
            )
            saldo_disponivel_c = max(
                0,
                reais_para_centavos(pontos * taxa_reais_por_ponto)
                - reais_para_centavos(total_sacado)
                - total_doado_c,
            )
            if valor_c > saldo_disponivel_c:
                raise ValueError(
                    f'Saldo insuficiente para doar. Disponível: R$ {centavos_para_reais(saldo_disponivel_c):.2f}'
                )

            doacao_id = f'DOA-{uuid.uuid4().hex[:8].upper()}'
            bonus_ecopoints = max(
                BONUS_ECOPOINTS_POR_REAL,
                int(round((valor_c / 100.0) * BONUS_ECOPOINTS_POR_REAL)),
            )

            self.conn.execute(
                """
                INSERT INTO doacao_causa (
                    id, usuario_id, causa_codigo, causa_titulo,
                    valor_centavos, ecopoints_bonus, origem, saque_id,
                    id_cliente, status, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'confirmada', ?)
                """,
                (
                    doacao_id,
                    usuario_id,
                    causa['codigo'],
                    causa['titulo'],
                    valor_c,
                    bonus_ecopoints,
                    origem_limpa,
                    saque_id,
                    chave,
                    agora_iso,
                ),
            )
            self.conn.execute(
                """
                INSERT INTO lancamento_financeiro (
                    id, usuario_id, solicitacao_id, saque_id, tipo,
                    valor_centavos, status, descricao, criado_em
                ) VALUES (?, ?, NULL, ?, 'DOACAO_CAUSA', ?, 'liquidado', ?, ?)
                """,
                (
                    str(uuid.uuid4()),
                    usuario_id,
                    saque_id,
                    valor_c,
                    f'Doação {doacao_id} para {causa["titulo"]}',
                    agora_iso,
                ),
            )
            self.conn.execute(
                """
                INSERT INTO gamificacao_movimento (
                    id, usuario_id, tipo, referencia_id, pontos_delta, descricao, criado_em
                ) VALUES (?, ?, 'BONUS_DOACAO', ?, ?, ?, ?)
                """,
                (
                    f'gmov-{uuid.uuid4().hex[:12]}',
                    usuario_id,
                    doacao_id,
                    bonus_ecopoints,
                    f'Bônus por doação solidária: {causa["titulo"]}',
                    agora_iso,
                ),
            )
            self.conn.execute(
                """
                INSERT OR IGNORE INTO notificacao
                    (id_usuario, timestamp, mensagem, chave_idempotencia)
                VALUES (?, ?, ?, ?)
                """,
                (
                    usuario_id,
                    ts_notif,
                    f'Doação de R$ {centavos_para_reais(valor_c):.2f} confirmada para {causa["titulo"]} '
                    f'(protocolo {doacao_id}) · +{bonus_ecopoints} EcoPoints creditados!',
                    f'doacao:{doacao_id}',
                ),
            )
            self.conn.commit()
            row = self.conn.execute(
                'SELECT * FROM doacao_causa WHERE id = ?',
                (doacao_id,),
            ).fetchone()
            item = self._formatar_doacao(row)
            item['repetido'] = False
            return item
        except Exception:
            if self.conn.in_transaction:
                self.conn.rollback()
            raise

    def listar_doacoes_usuario(self, usuario_id: str, limite: int = 50) -> list[dict]:
        rows = self.conn.execute(
            """
            SELECT * FROM doacao_causa
            WHERE usuario_id = ?
            ORDER BY criado_em DESC, rowid DESC
            LIMIT ?
            """,
            (usuario_id, limite),
        ).fetchall()
        return [self._formatar_doacao(r) for r in rows]

    def obter_painel_doacoes_cidadao(self, usuario_id: str) -> dict:
        comunidade_rows = self.conn.execute(
            """
            SELECT causa_codigo,
                   COALESCE(SUM(valor_centavos), 0) AS total_c,
                   COUNT(*) AS qtd
            FROM doacao_causa
            WHERE status != 'cancelada'
            GROUP BY causa_codigo
            """
        ).fetchall()
        por_causa_com = {
            r['causa_codigo']: (int(r['total_c'] or 0), int(r['qtd'] or 0))
            for r in comunidade_rows
        }

        minhas_rows = self.conn.execute(
            """
            SELECT causa_codigo,
                   COALESCE(SUM(valor_centavos), 0) AS total_c,
                   COUNT(*) AS qtd
            FROM doacao_causa
            WHERE usuario_id = ? AND status != 'cancelada'
            GROUP BY causa_codigo
            """,
            (usuario_id,),
        ).fetchall()
        por_causa_eu = {
            r['causa_codigo']: (int(r['total_c'] or 0), int(r['qtd'] or 0))
            for r in minhas_rows
        }

        causas = []
        total_comunidade_c = 0
        total_doacoes_comunidade = 0
        meu_total_c = 0
        minhas_qtd = 0
        for c in CAUSAS_DOACAO:
            cod = c['codigo']
            tot_c, qtd_c = por_causa_com.get(cod, (0, 0))
            eu_c, eu_q = por_causa_eu.get(cod, (0, 0))
            total_comunidade_c += tot_c
            total_doacoes_comunidade += qtd_c
            meu_total_c += eu_c
            minhas_qtd += eu_q
            causas.append({
                **c,
                'total_arrecadado': centavos_para_reais(tot_c),
                'total_doacoes': qtd_c,
                'meu_total': centavos_para_reais(eu_c),
            })

        return {
            'regra_bonus': f'+{BONUS_ECOPOINTS_POR_REAL} EcoPoints a cada R$ 1,00 doado',
            'valor_minimo': centavos_para_reais(MINIMO_DOACAO_CENTAVOS),
            'resumo': {
                'meu_total_doado': centavos_para_reais(meu_total_c),
                'minhas_doacoes': minhas_qtd,
                'total_comunidade': centavos_para_reais(total_comunidade_c),
                'total_doacoes_comunidade': total_doacoes_comunidade,
            },
            'causas': causas,
            'historico': self.listar_doacoes_usuario(usuario_id),
        }

    def listar_doacoes_admin(self) -> dict:
        rows = self.conn.execute(
            """
            SELECT d.*, u.nome AS usuario_nome, u.email AS usuario_email
            FROM doacao_causa d
            LEFT JOIN usuario u ON u.id = d.usuario_id
            ORDER BY CASE WHEN d.status = 'confirmada' THEN 0 ELSE 1 END,
                     d.criado_em DESC, d.rowid DESC
            LIMIT 100
            """
        ).fetchall()
        por_causa = {
            c['codigo']: {
                'codigo': c['codigo'],
                'titulo': c['titulo'],
                'organizacao': c['organizacao'],
                'pendente_repasse': 0,
                'ja_repassado': 0,
                'quantidade': 0,
            }
            for c in CAUSAS_DOACAO
        }
        itens = []
        pendente_total_c = 0
        repassado_total_c = 0
        for r in rows:
            val_c = int(r['valor_centavos'] or 0)
            st = str(r['status'] or 'confirmada')
            if st == 'repassada':
                repassado_total_c += val_c
            elif st != 'cancelada':
                pendente_total_c += val_c
            bucket = por_causa.get(r['causa_codigo'])
            if bucket and st != 'cancelada':
                bucket['quantidade'] += 1
                if st == 'repassada':
                    bucket['ja_repassado'] += val_c
                else:
                    bucket['pendente_repasse'] += val_c
            item = self._formatar_doacao(r)
            item['usuario_nome'] = r['usuario_nome'] or 'Cidadão'
            item['usuario_email'] = r['usuario_email'] or ''
            itens.append(item)

        resumo_causas = [
            {
                'codigo': b['codigo'],
                'titulo': b['titulo'],
                'organizacao': b['organizacao'],
                'quantidade': b['quantidade'],
                'pendente_repasse': centavos_para_reais(b['pendente_repasse']),
                'ja_repassado': centavos_para_reais(b['ja_repassado']),
            }
            for b in por_causa.values()
        ]
        return {
            'totais': {
                'pendente_repasse': centavos_para_reais(pendente_total_c),
                'ja_repassado': centavos_para_reais(repassado_total_c),
                'total_geral': centavos_para_reais(pendente_total_c + repassado_total_c),
                'quantidade': len(itens),
            },
            'por_causa': resumo_causas,
            'doacoes': itens,
        }

    def marcar_doacao_repassada_admin(self, doacao_id: str, admin_id: str) -> dict:
        agora_iso = datetime.now(timezone.utc).isoformat(timespec='seconds')
        row = self.conn.execute(
            'SELECT * FROM doacao_causa WHERE id = ?',
            (doacao_id,),
        ).fetchone()
        if not row:
            raise LookupError('Doação não encontrada.')
        if row['status'] == 'repassada':
            item = self._formatar_doacao(row)
            item['repetido'] = True
            return item
        with self.conn:
            self.conn.execute(
                """
                UPDATE doacao_causa
                SET status = 'repassada', repassada_em = ?, repassada_por = ?
                WHERE id = ?
                """,
                (agora_iso, admin_id, doacao_id),
            )
        atualizada = self.conn.execute(
            'SELECT * FROM doacao_causa WHERE id = ?',
            (doacao_id,),
        ).fetchone()
        item = self._formatar_doacao(atualizada)
        item['repetido'] = False
        return item

    @staticmethod
    def _formatar_doacao(row) -> dict:
        causa = _CAUSAS_POR_CODIGO.get(row['causa_codigo'], {})
        return {
            'id': row['id'],
            'protocolo': row['id'],
            'usuario_id': row['usuario_id'],
            'causa_codigo': row['causa_codigo'],
            'causa_titulo': row['causa_titulo'],
            'organizacao': causa.get('organizacao', 'Instituição parceira EcoTech'),
            'valor': centavos_para_reais(int(row['valor_centavos'] or 0)),
            'ecopoints_bonus': int(row['ecopoints_bonus'] or 0),
            'origem': row['origem'] or 'carteira',
            'saque_id': row['saque_id'],
            'status': row['status'] or 'confirmada',
            'repassada_em': row['repassada_em'],
            'criado_em': row['criado_em'],
        }
