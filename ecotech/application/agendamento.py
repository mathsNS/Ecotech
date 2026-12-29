"""Negociação consensual e validação de horários de coleta (regra 0.4)."""

from __future__ import annotations

from datetime import datetime, time, timedelta, timezone
from typing import Iterable, Optional

FUSO_BRASIL = timezone(timedelta(hours=-3))

DIAS_SEMANA_PT = (
    'Segunda',
    'Terça',
    'Quarta',
    'Quinta',
    'Sexta',
    'Sábado',
    'Domingo',
)

# Janela comercial padrão da coleta domiciliar: seg–sex 08:00–18:00, sáb 08:00–12:00
HORARIO_COMERCIAL_PADRAO: tuple[dict, ...] = (
    {'dia_semana': 0, 'inicio': '08:00', 'fim': '18:00'},
    {'dia_semana': 1, 'inicio': '08:00', 'fim': '18:00'},
    {'dia_semana': 2, 'inicio': '08:00', 'fim': '18:00'},
    {'dia_semana': 3, 'inicio': '08:00', 'fim': '18:00'},
    {'dia_semana': 4, 'inicio': '08:00', 'fim': '18:00'},
    {'dia_semana': 5, 'inicio': '08:00', 'fim': '12:00'},
)


def _parse_hora(valor: str) -> time:
    texto = str(valor or '').strip()
    if len(texto) == 5:
        texto = f'{texto}:00'
    return time.fromisoformat(texto)


def normalizar_horario_funcionamento(raw: Optional[Iterable[dict]]) -> list[dict]:
    """Valida e normaliza uma lista de janelas {dia_semana, inicio, fim}."""
    if not raw:
        return []
    normalizadas: list[dict] = []
    vistos: set[tuple[int, str, str]] = set()
    for item in raw:
        if not isinstance(item, dict):
            raise ValueError('Cada horário de funcionamento deve ser um objeto.')
        dia = int(item.get('dia_semana', -1))
        if dia < 0 or dia > 6:
            raise ValueError('dia_semana deve estar entre 0 (segunda) e 6 (domingo).')
        inicio_t = _parse_hora(item.get('inicio') or item.get('hora_inicio') or '')
        fim_t = _parse_hora(item.get('fim') or item.get('hora_fim') or '')
        if inicio_t >= fim_t:
            raise ValueError('Horário de abertura deve anteceder o fechamento.')
        inicio_s = inicio_t.strftime('%H:%M')
        fim_s = fim_t.strftime('%H:%M')
        chave = (dia, inicio_s, fim_s)
        if chave not in vistos:
            vistos.add(chave)
            normalizadas.append({
                'dia_semana': dia,
                'inicio': inicio_s,
                'fim': fim_s,
            })
    normalizadas.sort(key=lambda j: (j['dia_semana'], j['inicio']))
    return normalizadas


def normalizar_categorias_aceitas(raw: Optional[Iterable[str]]) -> list[str]:
    """Normaliza categorias aceitas de ponto/base ('*' ou lista de categorias)."""
    if not raw:
        return ['*']
    limpas = sorted({str(c or '').strip().lower() for c in raw if str(c or '').strip()})
    if not limpas or '*' in limpas:
        return ['*']
    return limpas


def categoria_aceita_no_ponto(categoria: str, categorias_aceitas: Iterable[str]) -> bool:
    aceitas = {str(c or '').strip().lower() for c in (categorias_aceitas or ['*']) if str(c or '').strip()}
    if not aceitas or '*' in aceitas:
        return True
    alvo = str(categoria or '').strip().lower()
    return alvo in aceitas


def validar_janela_domiciliar(inicio: datetime, fim: datetime) -> None:
    """Regra 0.4: coleta domiciliar apenas seg–sex 08:00–18:00 e sáb 08:00–12:00."""
    if inicio.date() != fim.date():
        raise ValueError('A janela de coleta deve iniciar e terminar no mesmo dia.')
    dia = inicio.weekday()
    if dia == 6:
        raise ValueError('Coleta domiciliar não está disponível aos domingos.')
    hora_ini = inicio.time()
    hora_fim = fim.time()
    limite_fim = time(12, 0) if dia == 5 else time(18, 0)
    if hora_ini < time(8, 0) or hora_fim > limite_fim:
        if dia == 5:
            raise ValueError('Aos sábados a coleta domiciliar atende das 08:00 às 12:00.')
        raise ValueError('Coleta domiciliar atende de segunda a sexta das 08:00 às 18:00.')


def validar_janela_ponto(
    inicio: datetime,
    fim: datetime,
    horario_funcionamento: Optional[list[dict]] = None,
) -> None:
    """Valida a entrega presencial conforme o horário cadastrado do ponto (ou padrão comercial)."""
    if inicio.date() != fim.date():
        raise ValueError('A entrega no ponto deve iniciar e terminar no mesmo dia.')
    janelas = horario_funcionamento if horario_funcionamento else list(HORARIO_COMERCIAL_PADRAO)
    dia = inicio.weekday()
    do_dia = [j for j in janelas if int(j['dia_semana']) == dia]
    if not do_dia:
        raise ValueError(
            f'O ponto de coleta não funciona em {DIAS_SEMANA_PT[dia]}.'
        )
    hora_ini = inicio.time()
    hora_fim = fim.time()
    for j in do_dia:
        abertura = _parse_hora(j['inicio'])
        fechamento = _parse_hora(j['fim'])
        if hora_ini >= abertura and hora_fim <= fechamento:
            return
    faixas = ', '.join(f'{j["inicio"]}–{j["fim"]}' for j in do_dia)
    raise ValueError(
        f'Horário fora do funcionamento do ponto em {DIAS_SEMANA_PT[dia]} ({faixas}).'
    )


def resumo_horario_funcionamento(horario_funcionamento: Optional[list[dict]]) -> str:
    janelas = horario_funcionamento if horario_funcionamento else list(HORARIO_COMERCIAL_PADRAO)
    if not horario_funcionamento:
        return 'Seg–Sex 08:00–18:00 · Sáb 08:00–12:00'
    partes = [
        f'{DIAS_SEMANA_PT[int(j["dia_semana"])][:3]} {j["inicio"]}–{j["fim"]}'
        for j in janelas
    ]
    return ' · '.join(partes)


def avaliar_status_funcionamento(
    horario_funcionamento: Optional[list[dict]],
    agora: Optional[datetime] = None,
) -> dict:
    """Avalia se o ponto esta aberto agora (fuso Brasil UTC-3) e qual a proxima janela."""
    if agora is None:
        instante = datetime.now(FUSO_BRASIL)
    elif agora.tzinfo is not None:
        instante = agora.astimezone(FUSO_BRASIL)
    else:
        instante = agora

    janelas = horario_funcionamento if horario_funcionamento else list(HORARIO_COMERCIAL_PADRAO)
    dia_atual = instante.weekday()
    hora_atual = instante.time()

    do_dia = sorted(
        (j for j in janelas if int(j['dia_semana']) == dia_atual),
        key=lambda j: j['inicio'],
    )
    for j in do_dia:
        abertura = _parse_hora(j['inicio'])
        fechamento = _parse_hora(j['fim'])
        if abertura <= hora_atual < fechamento:
            return {
                'aberto_agora': True,
                'status_funcionamento': 'aberto',
                'status_texto': f'Aberto agora · fecha às {j["fim"]}',
                'proximo_horario': f'Fecha hoje às {j["fim"]}',
            }

    # Procura proxima abertura nos proximos 7 dias
    for deslocamento in range(7):
        dia_alvo = (dia_atual + deslocamento) % 7
        candidatos = sorted(
            (j for j in janelas if int(j['dia_semana']) == dia_alvo),
            key=lambda j: j['inicio'],
        )
        for j in candidatos:
            abertura = _parse_hora(j['inicio'])
            if deslocamento == 0 and abertura <= hora_atual:
                continue
            if deslocamento == 0:
                rotulo = f'hoje às {j["inicio"]}'
            elif deslocamento == 1:
                rotulo = f'amanhã às {j["inicio"]}'
            else:
                rotulo = f'{DIAS_SEMANA_PT[dia_alvo][:3]} às {j["inicio"]}'
            return {
                'aberto_agora': False,
                'status_funcionamento': 'fechado',
                'status_texto': f'Fechado no momento · abre {rotulo}',
                'proximo_horario': f'Abre {rotulo}',
            }

    return {
        'aberto_agora': False,
        'status_funcionamento': 'fechado',
        'status_texto': 'Fechado no momento',
        'proximo_horario': None,
    }


class ServicoAgendamento:
    def __init__(self, dados):
        self._dados = dados

    @staticmethod
    def validar(
        inicio: datetime,
        fim: datetime,
        agora: Optional[datetime] = None,
        tipo_coleta: Optional[str] = None,
        horario_funcionamento: Optional[list[dict]] = None,
    ):
        agora = agora or datetime.now()
        if inicio >= fim:
            raise ValueError('início deve anteceder o fim')
        if inicio < agora:
            raise ValueError('janela não pode estar no passado')
        if (fim - inicio).total_seconds() > 24 * 3600:
            raise ValueError('janela não pode exceder 24 horas')
        tipo_norm = (tipo_coleta or '').strip().lower()
        if tipo_norm == 'domiciliar':
            validar_janela_domiciliar(inicio, fim)
        elif tipo_norm in ('ponto', 'entrega_ponto'):
            validar_janela_ponto(inicio, fim, horario_funcionamento)

    def _contexto_solicitacao(self, solicitacao_id: str) -> tuple[Optional[str], Optional[list[dict]]]:
        if not self._dados or not hasattr(self._dados, 'buscar_solicitacao'):
            return None, None
        sol = self._dados.buscar_solicitacao(solicitacao_id)
        if not sol:
            return None, None
        tipo = sol['tipo_coleta']
        horarios = None
        if tipo != 'domiciliar' and sol['id_ponto_coleta'] and hasattr(self._dados, 'buscar_config_ponto'):
            horarios = self._dados.buscar_config_ponto(sol['id_ponto_coleta']).get('horario_funcionamento')
        return tipo, horarios

    def solicitar(self, solicitacao_id, cidadao_id, inicio, fim, agora=None):
        agora = agora or datetime.now()
        tipo, horarios = self._contexto_solicitacao(solicitacao_id)
        self.validar(inicio, fim, agora, tipo_coleta=tipo, horario_funcionamento=horarios)
        return self._dados.registrar_janela_agendamento(
            solicitacao_id, cidadao_id, inicio.isoformat(), fim.isoformat(), agora.isoformat()
        )

    def propor(self, solicitacao_id, usuario_id, inicio, fim, agora=None):
        agora = agora or datetime.now()
        tipo, horarios = self._contexto_solicitacao(solicitacao_id)
        self.validar(inicio, fim, agora, tipo_coleta=tipo, horario_funcionamento=horarios)
        return self._dados.propor_agendamento(
            solicitacao_id, usuario_id, inicio.isoformat(), fim.isoformat(), agora.isoformat()
        )

    def aceitar(self, solicitacao_id, usuario_id, agora=None):
        agora = agora or datetime.now()
        return self._dados.aceitar_agendamento(solicitacao_id, usuario_id, agora.isoformat())

    def rejeitar(self, solicitacao_id, usuario_id, agora=None):
        agora = agora or datetime.now()
        return self._dados.rejeitar_agendamento(solicitacao_id, usuario_id, agora.isoformat())
