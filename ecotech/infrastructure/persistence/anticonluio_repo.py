"""Mixin SQLite para modelo anticonluio: piso universal, taxa fixa, proposta pré-contato e detector de subfaturamento (0.1b)."""

from __future__ import annotations

import json
import statistics
import uuid
from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP

from .ledger_repo import centavos_para_reais, reais_para_centavos


class AnticonluioRepoMixin:
    """Precificação universal por classe, taxa fixa por coleta e detecção de subfaturamento."""

    DESCONTO_TAXA_PLANO = {
        'free': Decimal('1.00'),
        'professional': Decimal('0.80'),
        'enterprise': Decimal('0.60'),
    }
    LIMIAR_QUEDA_PROPOSTA = Decimal('0.25')  # queda >= 25% na entrega dispara alerta
    LIMIAR_ABAIXO_MEDIANA = Decimal('0.70')  # < 70% da mediana da classe dispara alerta
    INCREMENTO_PENALIDADE = 0.08
    MAX_PENALIDADE_RANKING = 0.50

    @staticmethod
    def mapear_classe_preco(tipo_dispositivo: str = '', subcategoria: str = '') -> str:
        sub = str(subcategoria or '').strip().lower()
        tipo = str(tipo_dispositivo or '').strip().lower()
        if sub in ('tv', 'monitor') or 'tv' in sub:
            return 'tvs_monitores'
        if sub in ('geladeira', 'lavadora', 'ar_condicionado'):
            return 'linha_branca'
        if sub in ('micro_ondas',):
            return 'eletroportateis'
        if tipo == 'celular' or 'smartphone' in sub or 'iphone' in sub:
            return 'telefonia'
        if tipo == 'computador' or 'notebook' in sub or 'desktop' in sub:
            return 'informatica'
        if tipo == 'eletrodomestico':
            return 'linha_branca'
        return 'eletroportateis'

    def listar_pisos_classe(self) -> list[dict]:
        rows = self.conn.execute(
            "SELECT * FROM piso_classe_preco ORDER BY classe"
        ).fetchall()
        return [
            {
                'classe': r['classe'],
                'nome': r['nome'],
                'piso_reais_por_kg': centavos_para_reais(int(r['piso_centavos_por_kg'])),
                'piso_centavos_por_kg': int(r['piso_centavos_por_kg']),
                'taxa_fixa_reais': centavos_para_reais(int(r['taxa_fixa_ecotech_centavos'])),
                'taxa_fixa_centavos': int(r['taxa_fixa_ecotech_centavos']),
                'atualizado_em': r['atualizado_em'],
            }
            for r in rows
        ]

    def atualizar_piso_classe(
        self,
        classe: str,
        piso_reais_por_kg: float,
        taxa_fixa_reais: float,
        agora: str | None = None,
    ) -> dict:
        piso_c = reais_para_centavos(piso_reais_por_kg)
        taxa_c = reais_para_centavos(taxa_fixa_reais)
        if piso_c < 0 or taxa_c < 0:
            raise ValueError('Piso e taxa fixa devem ser não negativos.')
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        with self.conn:
            cur = self.conn.execute("""
                UPDATE piso_classe_preco
                SET piso_centavos_por_kg = ?,
                    taxa_fixa_ecotech_centavos = ?,
                    atualizado_em = ?
                WHERE classe = ?
            """, (piso_c, taxa_c, agora_iso, classe.strip().lower()))
        if cur.rowcount != 1:
            raise LookupError('Classe de preço não encontrada.')
        row = self.conn.execute(
            "SELECT * FROM piso_classe_preco WHERE classe = ?",
            (classe.strip().lower(),),
        ).fetchone()
        return {
            'classe': row['classe'],
            'nome': row['nome'],
            'piso_reais_por_kg': centavos_para_reais(int(row['piso_centavos_por_kg'])),
            'taxa_fixa_reais': centavos_para_reais(int(row['taxa_fixa_ecotech_centavos'])),
            'atualizado_em': row['atualizado_em'],
        }

    def calcular_piso_e_taxa_solicitacao(
        self, solicitacao_id: str, plano: str = 'free'
    ) -> dict:
        itens = self.buscar_itens_solicitacao(solicitacao_id)
        if itens:
            classe = self.mapear_classe_preco(
                itens[0]['tipo'], itens[0]['subcategoria']
            )
            peso = sum(
                float(i['peso_kg'] or 0.0) * int(i['quantidade'] or 1)
                for i in itens
            )
        else:
            sol = self.buscar_solicitacao(solicitacao_id)
            classe = (sol['classe_preco'] if sol and sol['classe_preco'] else 'eletroportateis')
            peso = float(sol['peso_estimado_kg'] or 1.0) if sol else 1.0

        row = self.conn.execute(
            "SELECT * FROM piso_classe_preco WHERE classe = ?", (classe,)
        ).fetchone()
        if not row:
            row = self.conn.execute(
                "SELECT * FROM piso_classe_preco WHERE classe = 'eletroportateis'"
            ).fetchone()
        piso_por_kg_c = int(row['piso_centavos_por_kg']) if row else 500
        taxa_base_c = int(row['taxa_fixa_ecotech_centavos']) if row else 800

        peso_dec = Decimal(str(max(0.1, round(peso, 3))))
        piso_minimo_c = int(
            (peso_dec * Decimal(piso_por_kg_c)).quantize(
                Decimal('1'), rounding=ROUND_HALF_UP
            )
        )
        fator_plano = self.DESCONTO_TAXA_PLANO.get(
            (plano or 'free').strip().lower(), Decimal('1.00')
        )
        taxa_fixa_c = int(
            (Decimal(taxa_base_c) * fator_plano).quantize(
                Decimal('1'), rounding=ROUND_HALF_UP
            )
        )
        return {
            'classe': classe,
            'peso_kg': round(peso, 3),
            'piso_centavos_por_kg': piso_por_kg_c,
            'piso_minimo_centavos': piso_minimo_c,
            'piso_minimo_reais': centavos_para_reais(piso_minimo_c),
            'taxa_fixa_centavos': taxa_fixa_c,
            'taxa_fixa_reais': centavos_para_reais(taxa_fixa_c),
            'plano': (plano or 'free').strip().lower(),
        }

    def registrar_proposta_oferta(
        self,
        oferta_id: str,
        empresa_id: str,
        valor_proposto_reais: float,
        agora: str | None = None,
    ) -> dict:
        """Registra proposta pré-contato na oferta (exige >= piso universal da classe)."""
        oferta = self.conn.execute(
            "SELECT * FROM oferta_coleta WHERE id = ? AND empresa_id = ?",
            (oferta_id, empresa_id),
        ).fetchone()
        if not oferta:
            raise LookupError('Oferta não encontrada para esta empresa.')
        if oferta['status'] not in ('ATIVA', 'ACEITA'):
            raise ValueError('A proposta só pode ser enviada para uma oferta ativa.')

        plano = self.buscar_plano_empresa(empresa_id)
        calc = self.calcular_piso_e_taxa_solicitacao(oferta['solicitacao_id'], plano=plano)
        valor_c = reais_para_centavos(valor_proposto_reais)
        if valor_c < calc['piso_minimo_centavos']:
            raise ValueError(
                f'Proposta abaixo do piso universal da classe ({calc["classe"]}): '
                f'mínimo de R$ {calc["piso_minimo_reais"]:.2f}.'
            )

        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        with self.conn:
            self.conn.execute("""
                UPDATE oferta_coleta
                SET valor_proposto_centavos = ?,
                    piso_minimo_centavos = ?,
                    taxa_fixa_centavos = ?,
                    proposta_enviada_em = ?
                WHERE id = ?
            """, (
                valor_c, calc['piso_minimo_centavos'], calc['taxa_fixa_centavos'],
                agora_iso, oferta_id,
            ))
            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET classe_preco = ?,
                    valor_proposta_aceita_centavos = ?,
                    piso_snapshot_centavos = ?,
                    taxa_fixa_snapshot_centavos = ?,
                    proposta_aceita_em = ?
                WHERE id = ?
            """, (
                calc['classe'], valor_c, calc['piso_minimo_centavos'],
                calc['taxa_fixa_centavos'], agora_iso, oferta['solicitacao_id'],
            ))
        return {
            'oferta_id': oferta_id,
            'solicitacao_id': oferta['solicitacao_id'],
            'classe': calc['classe'],
            'valor_proposto_centavos': valor_c,
            'valor_proposto_reais': centavos_para_reais(valor_c),
            'piso_minimo_reais': calc['piso_minimo_reais'],
            'taxa_fixa_reais': calc['taxa_fixa_reais'],
            'conta_pagar_empresa_reais': centavos_para_reais(
                valor_c + calc['taxa_fixa_centavos']
            ),
        }

    def avaliar_subfaturamento_e_penalizar(
        self,
        solicitacao_id: str,
        empresa_id: str,
        valor_final_reais: float,
        agora: str | None = None,
    ) -> dict:
        """Detecta queda >= 25% frente à proposta ou valor < 70% da mediana da classe."""
        sol = self.buscar_solicitacao(solicitacao_id)
        if not sol:
            return {'alerta': False}

        calc = self.calcular_piso_e_taxa_solicitacao(solicitacao_id)
        classe = sol['classe_preco'] or calc['classe']
        valor_final_c = reais_para_centavos(valor_final_reais)
        proposto_c = int(sol['valor_proposta_aceita_centavos'] or 0)

        motivos = []
        if proposto_c > 0:
            queda = Decimal(proposto_c - valor_final_c) / Decimal(proposto_c)
            if queda >= self.LIMIAR_QUEDA_PROPOSTA:
                pct = float((queda * Decimal('100')).quantize(Decimal('0.1')))
                motivos.append(
                    f'Redução de {pct:.1f}% entre proposta pré-contato '
                    f'(R$ {centavos_para_reais(proposto_c):.2f}) e valor final '
                    f'(R$ {centavos_para_reais(valor_final_c):.2f}).'
                )

        hist_rows = self.conn.execute("""
            SELECT COALESCE(valor_proposto, 0) AS val
            FROM solicitacao_descarte
            WHERE classe_preco = ? AND id <> ? AND valor_proposto IS NOT NULL
              AND valor_proposto > 0
            ORDER BY rowid DESC LIMIT 50
        """, (classe, solicitacao_id)).fetchall()
        valores_hist = [reais_para_centavos(r['val']) for r in hist_rows if r['val']]
        mediana_c = int(statistics.median(valores_hist)) if len(valores_hist) >= 3 else 0
        if mediana_c > 0 and Decimal(valor_final_c) < (Decimal(mediana_c) * self.LIMIAR_ABAIXO_MEDIANA):
            motivos.append(
                f'Valor final (R$ {centavos_para_reais(valor_final_c):.2f}) abaixo de 70% '
                f'da mediana da classe {classe} (R$ {centavos_para_reais(mediana_c):.2f}).'
            )

        if not motivos:
            with self.conn:
                self.conn.execute(
                    "UPDATE solicitacao_descarte SET classe_preco = COALESCE(classe_preco, ?) WHERE id = ?",
                    (classe, solicitacao_id),
                )
            return {'alerta': False, 'classe': classe, 'mediana_reais': centavos_para_reais(mediana_c)}

        motivo_texto = ' '.join(motivos)
        agora_iso = agora or datetime.now().isoformat(timespec='seconds')
        alerta_id = str(uuid.uuid4())
        with self.conn:
            self.conn.execute("""
                INSERT INTO alerta_subfaturamento (
                    id, solicitacao_id, empresa_id, classe,
                    valor_proposto_centavos, valor_final_centavos,
                    mediana_classe_centavos, motivo, resolvido, criado_em
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
            """, (
                alerta_id, solicitacao_id, empresa_id, classe,
                proposto_c, valor_final_c, mediana_c, motivo_texto, agora_iso,
            ))
            self.conn.execute("""
                UPDATE solicitacao_descarte
                SET classe_preco = ?, alerta_subfaturamento = 1, motivo_subfaturamento = ?
                WHERE id = ?
            """, (classe, motivo_texto, solicitacao_id))
            self.conn.execute("""
                UPDATE empresa
                SET penalidade_ranking = MIN(?, COALESCE(penalidade_ranking, 0.0) + ?)
                WHERE id_usuario = ?
            """, (self.MAX_PENALIDADE_RANKING, self.INCREMENTO_PENALIDADE, empresa_id))
            self.conn.execute("""
                INSERT INTO evento_operacional (tipo, solicitacao_id, detalhes, criado_em)
                VALUES ('ALERTA_SUBFATURAMENTO', ?, ?, ?)
            """, (
                solicitacao_id,
                json.dumps({'empresa_id': empresa_id, 'classe': classe, 'motivo': motivo_texto}, sort_keys=True),
                agora_iso,
            ))
            self._notificar_admins_interno(
                f'Alerta de subfaturamento na coleta #{solicitacao_id[:8]}: {motivo_texto}',
                f'solicitacao:{solicitacao_id}:subfaturamento:{alerta_id}',
                agora_iso,
            )
        return {
            'alerta': True,
            'alerta_id': alerta_id,
            'classe': classe,
            'motivo': motivo_texto,
            'mediana_reais': centavos_para_reais(mediana_c),
        }

    def listar_alertas_subfaturamento(self, apenas_abertos: bool = True):
        where = "WHERE a.resolvido = 0" if apenas_abertos else ""
        return self.conn.execute(f"""
            SELECT a.*, u.nome AS empresa_nome
            FROM alerta_subfaturamento a
            JOIN usuario u ON u.id = a.empresa_id
            {where}
            ORDER BY a.criado_em DESC
        """).fetchall()
