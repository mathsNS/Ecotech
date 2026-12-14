"""Persistência de gamificação: ledger de EcoPoints, check-in diário e resgates."""

from __future__ import annotations

import sqlite3
import uuid
from datetime import datetime, timedelta, timezone


class GamificacaoRepoMixin:
    """Mixin SQLite para persistência do ecossistema de gamificação."""

    def buscar_resumo_movimentos_gamificacao(self, usuario_id: str) -> dict:
        row = self.conn.execute(
            """
            SELECT
                COALESCE(SUM(CASE WHEN pontos_delta > 0 THEN pontos_delta ELSE 0 END), 0) AS ganhos,
                COALESCE(SUM(CASE WHEN pontos_delta < 0 THEN -pontos_delta ELSE 0 END), 0) AS gastos
            FROM gamificacao_movimento
            WHERE usuario_id = ?
            """,
            (usuario_id,),
        ).fetchone()
        return {
            'ganhos': int(row['ganhos'] or 0) if row else 0,
            'gastos': int(row['gastos'] or 0) if row else 0,
        }

    def listar_missoes_resgatadas(self, usuario_id: str) -> set[str]:
        rows = self.conn.execute(
            """
            SELECT referencia_id
            FROM gamificacao_movimento
            WHERE usuario_id = ? AND tipo = 'MISSAO_RESGATADA'
            """,
            (usuario_id,),
        ).fetchall()
        return {str(r['referencia_id']) for r in rows}

    def listar_checkins_usuario(self, usuario_id: str, limite: int = 30) -> list[dict]:
        rows = self.conn.execute(
            """
            SELECT id, data_ref, streak_dia, pontos_ganhos, criado_em
            FROM gamificacao_checkin
            WHERE usuario_id = ?
            ORDER BY data_ref DESC
            LIMIT ?
            """,
            (usuario_id, limite),
        ).fetchall()
        return [
            {
                'id': row['id'],
                'data_ref': row['data_ref'],
                'streak_dia': int(row['streak_dia']),
                'pontos_ganhos': int(row['pontos_ganhos']),
                'criado_em': row['criado_em'],
            }
            for row in rows
        ]

    def registrar_checkin_diario(
        self,
        *,
        usuario_id: str,
        data_ref: str,
        streak_dia: int,
        pontos_ganhos: int,
    ) -> dict:
        agora = datetime.now(timezone.utc).isoformat()
        checkin_id = f'chk-{uuid.uuid4().hex[:12]}'
        mov_id = f'gmov-{uuid.uuid4().hex[:12]}'
        try:
            with self.conn:
                self.conn.execute(
                    """
                    INSERT INTO gamificacao_checkin (
                        id, usuario_id, data_ref, streak_dia, pontos_ganhos, criado_em
                    ) VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (checkin_id, usuario_id, data_ref, streak_dia, pontos_ganhos, agora),
                )
                self.conn.execute(
                    """
                    INSERT INTO gamificacao_movimento (
                        id, usuario_id, tipo, referencia_id, pontos_delta, descricao, criado_em
                    ) VALUES (?, ?, 'CHECKIN_DIARIO', ?, ?, ?, ?)
                    """,
                    (
                        mov_id,
                        usuario_id,
                        data_ref,
                        int(pontos_ganhos),
                        f'Check-in diário (dia {streak_dia} da sequência)',
                        agora,
                    ),
                )
        except sqlite3.IntegrityError as exc:
            raise FileExistsError('Check-in de hoje já realizado.') from exc
        return {
            'id': checkin_id,
            'data_ref': data_ref,
            'streak_dia': streak_dia,
            'pontos_ganhos': int(pontos_ganhos),
            'criado_em': agora,
        }

    def registrar_resgate_missao(
        self,
        *,
        usuario_id: str,
        codigo_missao: str,
        titulo_missao: str,
        pontos_ganhos: int,
    ) -> dict:
        agora = datetime.now(timezone.utc).isoformat()
        mov_id = f'gmov-{uuid.uuid4().hex[:12]}'
        try:
            with self.conn:
                self.conn.execute(
                    """
                    INSERT INTO gamificacao_movimento (
                        id, usuario_id, tipo, referencia_id, pontos_delta, descricao, criado_em
                    ) VALUES (?, ?, 'MISSAO_RESGATADA', ?, ?, ?, ?)
                    """,
                    (
                        mov_id,
                        usuario_id,
                        codigo_missao,
                        int(pontos_ganhos),
                        f'Missão concluída: {titulo_missao}',
                        agora,
                    ),
                )
        except sqlite3.IntegrityError as exc:
            raise FileExistsError('Esta missão já foi resgatada.') from exc
        return {
            'id': mov_id,
            'codigo_missao': codigo_missao,
            'pontos_ganhos': int(pontos_ganhos),
            'criado_em': agora,
        }

    def evolucao_ecopoints(self, usuario_id: str):
        """Reproduz a mesma base do saldo, sem somar duas vezes uma coleta."""
        eventos = self.conn.execute("""
            SELECT 'base' AS origem, pontos, criado_em, saldo_anterior, id AS ordem
            FROM historico_pontos_base WHERE usuario_id = :usuario
            UNION ALL
            SELECT 'coleta', pontos, criado_em, 0, rowid
            FROM transacao_pontos WHERE usuario_id = :usuario
            UNION ALL
            SELECT 'bonus', pontos_delta, criado_em, 0, rowid
            FROM gamificacao_movimento WHERE usuario_id = :usuario AND pontos_delta > 0
        """, {'usuario': usuario_id})
        # A base antiga usa hora local. Os bônus e o histórico usam UTC.
        ordenados = []
        brasil = timezone(timedelta(hours=-3))
        for evento in eventos:
            try:
                instante = datetime.fromisoformat(evento['criado_em'].replace('Z', '+00:00'))
                local = instante.astimezone(brasil).replace(tzinfo=None)
            except (ValueError, OverflowError, OSError):
                local = datetime.min
            ordenados.append((local, evento))
        ordenados.sort(key=lambda item: (item[0], item[1]['ordem']))
        base = coletas = bonus = 0
        for instante, evento in ordenados:
            if evento['origem'] == 'base':
                base = evento['pontos']
            elif evento['origem'] == 'coleta':
                coletas += evento['pontos']
            else:
                bonus += evento['pontos']
            sem_data = evento['saldo_anterior'] or instante == datetime.min
            data = None if sem_data else instante.isoformat(timespec='seconds')
            yield max(base, coletas) + bonus, data

    def saldos_ecopoints(self, usuario_id: str) -> tuple[int, int, int]:
        cidadao = self.buscar_cidadao(usuario_id)
        pontos = int(cidadao['pontos'] or 0) if cidadao else 0
        pontos_ledger = self.conn.execute(
            "SELECT COALESCE(SUM(pontos), 0) FROM transacao_pontos WHERE usuario_id = ?",
            (usuario_id,),
        ).fetchone()[0]
        movs = self.buscar_resumo_movimentos_gamificacao(usuario_id)
        acumulados = max(pontos, pontos_ledger) + movs['ganhos']
        return max(0, acumulados - movs['gastos']), acumulados, movs['gastos']

    def registrar_resgate_recompensa(
        self,
        *,
        usuario_id: str,
        recompensa_codigo: str,
        recompensa_titulo: str,
        categoria: str,
        custo_ecopoints: int,
        codigo_voucher: str,
        unica: bool,
        id_cliente: str = '',
    ) -> dict:
        agora = datetime.now(timezone.utc).isoformat()
        if not isinstance(id_cliente, str) or len(id_cliente) > 100:
            raise ValueError('Chave de idempotência inválida.')
        chave = id_cliente.strip()
        identificador = uuid.uuid5(uuid.NAMESPACE_URL, f'ecotech:resgate:{usuario_id}:{chave}') if chave else uuid.uuid4()
        resgate_id = f'resg-{identificador.hex}'
        mov_id = f'gmov-{uuid.uuid4().hex[:12]}'
        with self.transacao_imediata():
            if chave:
                existente = self.conn.execute(
                    "SELECT * FROM gamificacao_resgate WHERE id = ? AND usuario_id = ?",
                    (resgate_id, usuario_id),
                ).fetchone()
                if existente:
                    if existente['recompensa_codigo'] != recompensa_codigo:
                        raise ValueError('Chave já utilizada para outra recompensa.')
                    item = dict(existente)
                    item.pop('usuario_id')
                    item['repetido'] = True
                    return item
            if unica and self.conn.execute(
                "SELECT 1 FROM gamificacao_resgate WHERE usuario_id = ? AND recompensa_codigo = ?",
                (usuario_id, recompensa_codigo),
            ).fetchone():
                raise FileExistsError('Você já desbloqueou este selo exclusivo.')
            saldo, _, _ = self.saldos_ecopoints(usuario_id)
            if saldo < custo_ecopoints:
                raise ValueError(
                    f'Saldo insuficiente: você tem {saldo} EcoPoints e precisa de {custo_ecopoints}.'
                )
            self.conn.execute(
                """
                INSERT INTO gamificacao_resgate (
                    id, usuario_id, recompensa_codigo, recompensa_titulo,
                    categoria, custo_ecopoints, codigo_voucher, status, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 'ativo', ?)
                """,
                (
                    resgate_id,
                    usuario_id,
                    recompensa_codigo,
                    recompensa_titulo,
                    categoria,
                    int(custo_ecopoints),
                    codigo_voucher,
                    agora,
                ),
            )
            self.conn.execute(
                """
                INSERT INTO gamificacao_movimento (
                    id, usuario_id, tipo, referencia_id, pontos_delta, descricao, criado_em
                ) VALUES (?, ?, 'RESGATE_RECOMPENSA', ?, ?, ?, ?)
                """,
                (
                    mov_id,
                    usuario_id,
                    resgate_id,
                    -int(custo_ecopoints),
                    f'Resgate: {recompensa_titulo}',
                    agora,
                ),
            )
        return {
            'id': resgate_id,
            'recompensa_codigo': recompensa_codigo,
            'recompensa_titulo': recompensa_titulo,
            'categoria': categoria,
            'custo_ecopoints': int(custo_ecopoints),
            'codigo_voucher': codigo_voucher,
            'status': 'ativo',
            'criado_em': agora,
        }

    def listar_resgates_gamificacao(self, usuario_id: str) -> list[dict]:
        rows = self.conn.execute(
            """
            SELECT id, recompensa_codigo, recompensa_titulo, categoria,
                   custo_ecopoints, codigo_voucher, status, criado_em
            FROM gamificacao_resgate
            WHERE usuario_id = ?
            ORDER BY criado_em DESC, rowid DESC
            """,
            (usuario_id,),
        ).fetchall()
        return [
            {
                'id': row['id'],
                'recompensa_codigo': row['recompensa_codigo'],
                'recompensa_titulo': row['recompensa_titulo'],
                'categoria': row['categoria'],
                'custo_ecopoints': int(row['custo_ecopoints']),
                'codigo_voucher': row['codigo_voucher'],
                'status': row['status'],
                'criado_em': row['criado_em'],
            }
            for row in rows
        ]

    def contar_avaliacoes_cidadao(self, usuario_id: str) -> int:
        row = self.conn.execute(
            "SELECT COUNT(*) AS total FROM avaliacao_empresa WHERE cidadao_id = ?",
            (usuario_id,),
        ).fetchone()
        return int(row['total'] or 0) if row else 0

    def listar_participantes_ranking_gamificacao(self) -> list[dict]:
        """Retorna cidadãos ativos com pontos acumulados e peso destinado."""
        rows = self.conn.execute(
            """
            SELECT
                u.id,
                u.nome,
                MAX(COALESCE(c.pontos, 0), (
                    SELECT COALESCE(SUM(t.pontos), 0) FROM transacao_pontos t
                    WHERE t.usuario_id = u.id
                )) AS pontos_base,
                COALESCE((
                    SELECT SUM(CASE WHEN gm.pontos_delta > 0 THEN gm.pontos_delta ELSE 0 END)
                    FROM gamificacao_movimento gm
                    WHERE gm.usuario_id = u.id
                ), 0) AS pontos_gamificacao,
                COALESCE((
                    SELECT SUM(COALESCE(s.peso_confirmado_kg, 0))
                    FROM solicitacao_descarte s
                    WHERE s.id_usuario = u.id
                      AND LOWER(COALESCE(s.estado, '')) IN ('reciclado', 'reutilizado', 'descartado')
                ), 0) AS peso_finalizado_kg,
                COALESCE((
                    SELECT COUNT(*)
                    FROM solicitacao_descarte s
                    WHERE s.id_usuario = u.id
                      AND LOWER(COALESCE(s.estado, '')) IN ('reciclado', 'reutilizado', 'descartado')
                ), 0) AS descartes_concluidos
            FROM usuario u
            INNER JOIN cidadao c ON c.id_usuario = u.id
            WHERE COALESCE(u.ativo, 1) = 1
            """
        ).fetchall()
        return [
            {
                'usuario_id': row['id'],
                'nome': row['nome'] or 'Cidadão EcoTech',
                'pontos_acumulados': int(row['pontos_base'] or 0) + int(row['pontos_gamificacao'] or 0),
                'peso_kg': round(float(row['peso_finalizado_kg'] or 0.0), 2),
                'descartes_concluidos': int(row['descartes_concluidos'] or 0),
            }
            for row in rows
        ]
