"""Regras de negócio de Gamificação EcoTech: Tiers, Check-in, Missões, Conquistas, Recompensas e Ranking."""

from __future__ import annotations

import uuid
from datetime import date, datetime, timedelta, timezone

TIERS_GAMIFICACAO = (
    {'nome': 'Bronze', 'minimo': 0, 'proximo_nome': 'Prata', 'proximo_meta': 300, 'multiplicador': 1.00},
    {'nome': 'Prata', 'minimo': 300, 'proximo_nome': 'Ouro', 'proximo_meta': 600, 'multiplicador': 1.15},
    {'nome': 'Ouro', 'minimo': 600, 'proximo_nome': 'Platina', 'proximo_meta': 1200, 'multiplicador': 1.30},
    {'nome': 'Platina', 'minimo': 1200, 'proximo_nome': None, 'proximo_meta': None, 'multiplicador': 1.50},
)

CHECKIN_RECOMPENSAS_BASE = (10, 15, 20, 25, 35, 50, 100)

CATALOGO_RECOMPENSAS = (
    {
        'codigo': 'cupom_cafe_verde',
        'titulo': 'Cupom R$ 15 em Parceiro Local',
        'descricao': 'Voucher promocional para uso em cafeterias e estabelecimentos sustentáveis parceiros.',
        'categoria': 'cupom',
        'custo_ecopoints': 250,
        'unica': False,
        'prefixo_voucher': 'ECO-CUPOM',
    },
    {
        'codigo': 'plantio_arvore_nativa',
        'titulo': 'Plantio de 1 Árvore Nativa',
        'descricao': 'Financie o plantio de uma muda nativa (Caatinga/Cerrado) em projeto ambiental parceiro com código de registro.',
        'categoria': 'impacto',
        'custo_ecopoints': 300,
        'unica': False,
        'prefixo_voucher': 'ECO-ARVORE',
    },
    {
        'codigo': 'selo_embaixador_verde',
        'titulo': 'Selo Exclusivo: Embaixador Verde',
        'descricao': 'Conquista permanente exibida no seu perfil e na sua coleção da EcoTech.',
        'categoria': 'selo',
        'custo_ecopoints': 350,
        'unica': True,
        'prefixo_voucher': 'SELO-EMBAIXADOR',
    },
    {
        'codigo': 'cupom_manutencao_tech',
        'titulo': '20% OFF Assistência Técnica',
        'descricao': 'Desconto em manutenção e prolongamento de vida útil de eletrônicos em oficinas parceiras.',
        'categoria': 'cupom',
        'custo_ecopoints': 400,
        'unica': False,
        'prefixo_voucher': 'ECO-TECH20',
    },
    {
        'codigo': 'doacao_ong_inclusao',
        'titulo': 'Apoio à Inclusão Digital',
        'descricao': 'Reverta seus EcoPoints em apoio para recondicionamento de computadores destinados a escolas públicas.',
        'categoria': 'impacto',
        'custo_ecopoints': 500,
        'unica': False,
        'prefixo_voucher': 'ECO-DOACAO',
    },
    {
        'codigo': 'selo_pioneiro_circular',
        'titulo': 'Selo Exclusivo: Pioneiro Circular',
        'descricao': 'Selo raro de destaque máximo para cidadãos referência em economia circular.',
        'categoria': 'selo',
        'custo_ecopoints': 700,
        'unica': True,
        'prefixo_voucher': 'SELO-PIONEIRO',
    },
)

_ESTADOS_FINAIS = {'reciclado', 'reutilizado', 'descartado'}


def abreviar_nome_privacidade(nome: str) -> str:
    partes = [p for p in str(nome or '').strip().split() if p]
    if not partes:
        return 'Cidadão E.'
    if len(partes) == 1:
        return partes[0]
    return f'{partes[0]} {partes[-1][0].upper()}.'


def calcular_tier_gamificacao(pontos_acumulados: int) -> dict:
    pontos = max(0, int(pontos_acumulados))
    atual = TIERS_GAMIFICACAO[0]
    for tier in TIERS_GAMIFICACAO:
        if pontos >= tier['minimo']:
            atual = tier
    proximo_meta = atual['proximo_meta']
    if proximo_meta:
        faixa = max(1, proximo_meta - atual['minimo'])
        progresso_pct = min(100, max(0, round(((pontos - atual['minimo']) / faixa) * 100)))
        faltam = max(0, proximo_meta - pontos)
    else:
        progresso_pct = 100
        faltam = 0
    return {
        'nome': atual['nome'],
        'multiplicador': atual['multiplicador'],
        'minimo': atual['minimo'],
        'proximo_nome': atual['proximo_nome'],
        'proximo_meta': proximo_meta,
        'faltam_pontos': faltam,
        'progresso_pct': progresso_pct,
        'niveis': [
            {
                'nome': t['nome'],
                'minimo': t['minimo'],
                'multiplicador': t['multiplicador'],
                'alcancado': pontos >= t['minimo'],
                'atual': t['nome'] == atual['nome'],
            }
            for t in TIERS_GAMIFICACAO
        ],
    }


def _data_hoje_local() -> date:
    # Fuso horário padrão Brasil (UTC-3) para virada diária previsível.
    return (datetime.now(timezone.utc) - timedelta(hours=3)).date()


def _calcular_estado_checkin(checkins: list[dict], multiplicador: float, hoje: date) -> dict:
    hoje_str = hoje.isoformat()
    ontem_str = (hoje - timedelta(days=1)).isoformat()

    ultimo = checkins[0] if checkins else None
    ja_fez_hoje = bool(ultimo and ultimo['data_ref'] == hoje_str)

    if ja_fez_hoje:
        streak_atual = int(ultimo['streak_dia'])
        proximo_dia = (streak_atual % 7) + 1
    elif ultimo and ultimo['data_ref'] == ontem_str:
        streak_atual = int(ultimo['streak_dia'])
        proximo_dia = (streak_atual % 7) + 1
    else:
        streak_atual = 0
        proximo_dia = 1

    dia_alvo = streak_atual if ja_fez_hoje else proximo_dia
    base_hoje = CHECKIN_RECOMPENSAS_BASE[dia_alvo - 1]
    total_hoje = max(1, round(base_hoje * multiplicador))

    dias = []
    for idx, base in enumerate(CHECKIN_RECOMPENSAS_BASE, start=1):
        concluido = idx <= streak_atual if (ja_fez_hoje or (ultimo and ultimo['data_ref'] == ontem_str and streak_atual < 7)) else False
        eh_hoje = (idx == dia_alvo)
        dias.append({
            'dia': idx,
            'pontos_base': base,
            'pontos_total': max(1, round(base * multiplicador)),
            'concluido': concluido,
            'atual': eh_hoje,
        })

    return {
        'ja_fez_hoje': ja_fez_hoje,
        'data_hoje': hoje_str,
        'streak_atual': streak_atual,
        'proximo_dia': proximo_dia,
        'recompensa_hoje_base': base_hoje,
        'recompensa_hoje_total': total_hoje,
        'maior_streak': max((int(c['streak_dia']) for c in checkins), default=0),
        'dias': dias,
    }


def _construir_missoes(
    *,
    solicitacoes: list,
    total_avaliacoes: int,
    resgatadas: set[str],
    multiplicador: float,
) -> list[dict]:
    finalizadas = [
        s for s in solicitacoes
        if s.estado.obter_nome().strip().lower() in _ESTADOS_FINAIS
    ]
    total_finalizadas = len(finalizadas)
    peso_finalizado = round(
        sum(
            float(getattr(s, 'peso_confirmado_kg', None) or s.calcular_peso_total())
            for s in finalizadas
        ),
        2,
    )
    entregas_em_ponto = sum(
        1 for s in finalizadas
        if getattr(s, 'ponto_coleta', None) is not None
    )
    total_aparelhos = sum(
        int(item.quantidade)
        for s in solicitacoes
        for item in (s.itens or [])
    )

    definicoes = [
        (
            'primeiro_descarte',
            'Primeiro descarte concluído',
            'Finalize sua primeira solicitação de descarte eletrônico na EcoTech.',
            min(total_finalizadas, 1),
            1,
            'descarte',
            80,
        ),
        (
            'avaliar_empresa',
            'Avaliar empresa parceira',
            'Envie uma avaliação após a conclusão de um descarte para fortalecer a rede.',
            min(total_avaliacoes, 1),
            1,
            'avaliação',
            70,
        ),
        (
            'usar_ecoponto',
            'Usar um Ecoponto parceiro',
            'Conclua uma entrega presencial em um ponto de coleta credenciado.',
            min(entregas_em_ponto, 1),
            1,
            'entrega',
            100,
        ),
        (
            'tres_descartes',
            'Reciclador frequente',
            'Conclua 3 solicitações de descarte para consolidar o hábito sustentável.',
            min(total_finalizadas, 3),
            3,
            'descartes',
            150,
        ),
        (
            'peso_5kg',
            'Guardião de 5 kg de REEE',
            'Acumule 5 kg de resíduos eletroeletrônicos corretamente destinados.',
            min(peso_finalizado, 5.0),
            5,
            'kg',
            180,
        ),
        (
            'reciclar_15_aparelhos',
            'Recicle 15 aparelhos',
            'Descarte 15 dispositivos eletrônicos e desbloqueie a recompensa especial.',
            min(total_aparelhos, 15),
            15,
            'aparelhos',
            250,
        ),
    ]

    missoes = []
    for codigo, titulo, desc, atual, meta, unidade, base in definicoes:
        concluida = float(atual) >= float(meta)
        ja_resgatada = codigo in resgatadas
        status = (
            'resgatada'
            if ja_resgatada
            else ('pronta_para_resgate' if concluida else 'em_andamento')
        )
        progresso_pct = min(100, round((float(atual) / float(meta)) * 100)) if meta else 100
        missoes.append({
            'codigo': codigo,
            'titulo': titulo,
            'descricao': desc,
            'atual': round(atual, 2) if isinstance(atual, float) else int(atual),
            'meta': meta,
            'unidade': unidade,
            'progresso_pct': progresso_pct,
            'recompensa_base': base,
            'recompensa_total': max(1, round(base * multiplicador)),
            'status': status,
        })
    return missoes


def _construir_conquistas(
    *,
    total_finalizadas: int,
    peso_finalizado: float,
    total_avaliacoes: int,
    maior_streak: int,
    tier_nome: str,
    codigos_resgatados: set[str],
) -> list[dict]:
    return [
        {
            'codigo': 'primeiro_passo',
            'titulo': 'Primeiro Passo',
            'descricao': 'Concluiu seu primeiro descarte sustentável.',
            'icone': 'leaf',
            'desbloqueada': total_finalizadas >= 1,
            'exclusiva': False,
        },
        {
            'codigo': 'eco_5kg',
            'titulo': 'Guardião 5 kg',
            'descricao': 'Destinou 5 kg ou mais de lixo eletrônico.',
            'icone': 'shield',
            'desbloqueada': peso_finalizado >= 5.0,
            'exclusiva': False,
        },
        {
            'codigo': 'eco_15kg',
            'titulo': 'Herói Circular',
            'descricao': 'Ultrapassou 15 kg de eletrônicos reciclados.',
            'icone': 'award',
            'desbloqueada': peso_finalizado >= 15.0,
            'exclusiva': False,
        },
        {
            'codigo': 'avaliador',
            'titulo': 'Voz da Comunidade',
            'descricao': 'Avaliou o atendimento de uma empresa parceira.',
            'icone': 'star',
            'desbloqueada': total_avaliacoes >= 1,
            'exclusiva': False,
        },
        {
            'codigo': 'constancia_7d',
            'titulo': 'Constância 7 Dias',
            'descricao': 'Completou uma sequência de 7 check-ins diários.',
            'icone': 'flame',
            'desbloqueada': maior_streak >= 7,
            'exclusiva': False,
        },
        {
            'codigo': 'tier_ouro',
            'titulo': 'Elite Ouro+',
            'descricao': 'Alcançou o nível Ouro ou Platina na EcoTech.',
            'icone': 'crown',
            'desbloqueada': tier_nome in {'Ouro', 'Platina'},
            'exclusiva': False,
        },
        {
            'codigo': 'selo_embaixador_verde',
            'titulo': 'Embaixador Verde',
            'descricao': 'Selo exclusivo desbloqueado na loja de EcoPoints.',
            'icone': 'gem',
            'desbloqueada': 'selo_embaixador_verde' in codigos_resgatados,
            'exclusiva': True,
        },
        {
            'codigo': 'selo_pioneiro_circular',
            'titulo': 'Pioneiro Circular',
            'descricao': 'Selo raro exclusivo para referência em economia circular.',
            'icone': 'trophy',
            'desbloqueada': 'selo_pioneiro_circular' in codigos_resgatados,
            'exclusiva': True,
        },
    ]


def _construir_ranking(dados, usuario_id: str, hoje: date) -> dict:
    meses = (
        'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
        'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
    )
    participantes = dados.listar_participantes_ranking_gamificacao()
    participantes.sort(
        key=lambda p: (
            int(p['pontos_acumulados']),
            float(p['peso_kg']),
            int(p['descartes_concluidos']),
        ),
        reverse=True,
    )

    itens = []
    minha_posicao = None
    for idx, p in enumerate(participantes, start=1):
        eh_voce = p['usuario_id'] == usuario_id
        if eh_voce:
            minha_posicao = idx
        if idx <= 10:
            tier_info = calcular_tier_gamificacao(p['pontos_acumulados'])
            itens.append({
                'posicao': idx,
                'nome': abreviar_nome_privacidade(p['nome']),
                'tier': tier_info['nome'],
                'pontos_acumulados': int(p['pontos_acumulados']),
                'peso_kg': round(float(p['peso_kg']), 2),
                'descartes': int(p['descartes_concluidos']),
                'eh_voce': eh_voce,
            })

    return {
        'periodo_label': f'{meses[hoje.month - 1]} / {hoje.year}',
        'minha_posicao': minha_posicao,
        'total_participantes': len(participantes),
        'itens': itens,
    }


class ServicoGamificacao:
    """Coordena o painel completo de gamificação do cidadão."""

    def __init__(self, dados, servico_descarte) -> None:
        self._dados = dados
        self._servico_descarte = servico_descarte

    def resumo_perfil(self, usuario_id: str) -> dict:
        """O perfil mostra o saldo da loja e usa o acumulado para nível e posição."""
        saldo, acumulados, _ = self._dados.saldos_ecopoints(usuario_id)
        nivel = calcular_tier_gamificacao(acumulados)
        return {
            'pontos': saldo,
            'ecopoints_acumulados': acumulados,
            'tier': {
                'nome': nivel['nome'],
                'meta': nivel['proximo_meta'],
                'proximo_nome': nivel['proximo_nome'] or '-',
                'progresso_pct': nivel['progresso_pct'],
            },
            'rank': _construir_ranking(self._dados, usuario_id, _data_hoje_local())['minha_posicao'],
        }

    def obter_painel(self, usuario_id: str, *, hoje: date | None = None) -> dict:
        data_ref = hoje or _data_hoje_local()
        saldo_ecopoints, acumulados, gastos = self._dados.saldos_ecopoints(usuario_id)
        tier = calcular_tier_gamificacao(acumulados)
        metas = [n for n in tier['niveis'] if n['alcancado'] and n['minimo'] > 0]
        if metas:
            for pontos, instante in self._dados.evolucao_ecopoints(usuario_id):
                while metas and pontos >= metas[0]['minimo']:
                    nivel = metas.pop(0)
                    nivel['alcancado_em'] = instante
                    nivel['pontos_ao_alcancar'] = pontos if instante else None
                if not metas:
                    break
        multiplicador = float(tier['multiplicador'])

        solicitacoes = [
            s
            for s in self._servico_descarte.listar_solicitacoes()
            if getattr(s.usuario, 'id', None) == usuario_id
        ]
        finalizadas = [
            s for s in solicitacoes
            if s.estado.obter_nome().strip().lower() in _ESTADOS_FINAIS
        ]
        peso_total = round(
            sum(
                float(getattr(s, 'peso_confirmado_kg', None) or s.calcular_peso_total())
                for s in finalizadas
            ),
            2,
        )
        co2_evitado = round(sum(float(s.calcular_impacto_total()) for s in finalizadas), 2)

        checkins = self._dados.listar_checkins_usuario(usuario_id)
        checkin_info = _calcular_estado_checkin(checkins, multiplicador, data_ref)

        resgatadas = self._dados.listar_missoes_resgatadas(usuario_id)
        total_avaliacoes = self._dados.contar_avaliacoes_cidadao(usuario_id)
        missoes = _construir_missoes(
            solicitacoes=solicitacoes,
            total_avaliacoes=total_avaliacoes,
            resgatadas=resgatadas,
            multiplicador=multiplicador,
        )

        resgates = self._dados.listar_resgates_gamificacao(usuario_id)
        codigos_resgatados = {r['recompensa_codigo'] for r in resgates}
        conquistas = _construir_conquistas(
            total_finalizadas=len(finalizadas),
            peso_finalizado=peso_total,
            total_avaliacoes=total_avaliacoes,
            maior_streak=checkin_info['maior_streak'],
            tier_nome=tier['nome'],
            codigos_resgatados=codigos_resgatados,
        )

        recompensas = []
        for item in CATALOGO_RECOMPENSAS:
            ja_unica = bool(item['unica'] and item['codigo'] in codigos_resgatados)
            recompensas.append({
                'codigo': item['codigo'],
                'titulo': item['titulo'],
                'descricao': item['descricao'],
                'categoria': item['categoria'],
                'custo_ecopoints': item['custo_ecopoints'],
                'unica': item['unica'],
                'ja_resgatada_unica': ja_unica,
                'pode_resgatar': (not ja_unica) and (saldo_ecopoints >= item['custo_ecopoints']),
            })

        ranking = _construir_ranking(self._dados, usuario_id, data_ref)

        return {
            'resumo': {
                'saldo_ecopoints': saldo_ecopoints,
                'ecopoints_acumulados': acumulados,
                'ecopoints_gastos': gastos,
                'peso_total_kg': peso_total,
                'co2_evitado_kg': co2_evitado,
                'total_descartes': len(finalizadas),
                'missoes_prontas': sum(1 for m in missoes if m['status'] == 'pronta_para_resgate'),
            },
            'tier': tier,
            'checkin': checkin_info,
            'missoes': missoes,
            'conquistas': conquistas,
            'recompensas': recompensas,
            'resgates': resgates,
            'ranking': ranking,
        }

    def realizar_checkin(self, usuario_id: str, *, hoje: date | None = None) -> dict:
        data_ref = hoje or _data_hoje_local()
        painel = self.obter_painel(usuario_id, hoje=data_ref)
        checkin = painel['checkin']
        if checkin['ja_fez_hoje']:
            raise FileExistsError('Você já realizou o check-in diário de hoje.')

        streak_dia = int(checkin['proximo_dia'])
        pontos = int(checkin['recompensa_hoje_total'])
        registro = self._dados.registrar_checkin_diario(
            usuario_id=usuario_id,
            data_ref=data_ref.isoformat(),
            streak_dia=streak_dia,
            pontos_ganhos=pontos,
        )
        return {
            'registro': registro,
            'mensagem': f'Check-in dia {streak_dia} concluído! +{pontos} EcoPoints creditados.',
            'painel': self.obter_painel(usuario_id, hoje=data_ref),
        }

    def resgatar_missao(self, usuario_id: str, codigo_missao: str) -> dict:
        painel = self.obter_painel(usuario_id)
        missao = next(
            (m for m in painel['missoes'] if m['codigo'] == codigo_missao),
            None,
        )
        if missao is None:
            raise KeyError('Missão não encontrada.')
        if missao['status'] == 'resgatada':
            raise FileExistsError('Esta missão já foi resgatada.')
        if missao['status'] != 'pronta_para_resgate':
            raise ValueError('Conclua a meta desta missão antes de resgatar os EcoPoints.')

        registro = self._dados.registrar_resgate_missao(
            usuario_id=usuario_id,
            codigo_missao=codigo_missao,
            titulo_missao=missao['titulo'],
            pontos_ganhos=int(missao['recompensa_total']),
        )
        return {
            'registro': registro,
            'mensagem': f'Missão "{missao["titulo"]}" resgatada! +{missao["recompensa_total"]} EcoPoints.',
            'painel': self.obter_painel(usuario_id),
        }

    def resgatar_recompensa(
        self, usuario_id: str, codigo_recompensa: str, id_cliente: str = ''
    ) -> dict:
        item = next(
            (r for r in CATALOGO_RECOMPENSAS if r['codigo'] == codigo_recompensa),
            None,
        )
        if item is None:
            raise KeyError('Recompensa não encontrada no catálogo.')

        custo = int(item['custo_ecopoints'])

        voucher = (
            item['prefixo_voucher']
            if item['categoria'] == 'selo'
            else f"{item['prefixo_voucher']}-{uuid.uuid4().hex[:6].upper()}"
        )
        resgate = self._dados.registrar_resgate_recompensa(
            usuario_id=usuario_id,
            recompensa_codigo=item['codigo'],
            recompensa_titulo=item['titulo'],
            categoria=item['categoria'],
            custo_ecopoints=custo,
            codigo_voucher=voucher,
            unica=item['unica'],
            id_cliente=id_cliente,
        )
        return {
            'resgate': resgate,
            'mensagem': f'Recompensa "{item["titulo"]}" resgatada com sucesso!',
            'painel': self.obter_painel(usuario_id),
        }
