"""Testes de validação de horários comerciais, pontos de coleta e categorias (regra 0.4)."""

from datetime import datetime

import pytest

from ecotech.application.agendamento import (
    ServicoAgendamento,
    categoria_aceita_no_ponto,
    normalizar_categorias_aceitas,
    normalizar_horario_funcionamento,
    validar_janela_domiciliar,
    validar_janela_ponto,
)
from ecotech.domain.descarte import PontoColeta
from ecotech.domain.usuarios import Empresa
from ecotech.infrastructure.persistence.dados import Dados


def test_domiciliar_aceita_segunda_a_sexta_8_as_18_e_sabado_8_as_12():
    # Segunda 2026-12-07 08:00-18:00 -> ok
    validar_janela_domiciliar(datetime(2026, 12, 7, 8, 0), datetime(2026, 12, 7, 18, 0))
    # Sabado 2026-12-12 08:00-12:00 -> ok
    validar_janela_domiciliar(datetime(2026, 12, 12, 8, 0), datetime(2026, 12, 12, 12, 0))


def test_domiciliar_rejeita_domingo_e_fora_do_expediente():
    # Domingo 2026-12-13
    with pytest.raises(ValueError, match='domingos'):
        validar_janela_domiciliar(datetime(2026, 12, 13, 9, 0), datetime(2026, 12, 13, 11, 0))
    # Segunda apos 18h
    with pytest.raises(ValueError, match='08:00 às 18:00'):
        validar_janela_domiciliar(datetime(2026, 12, 7, 17, 0), datetime(2026, 12, 7, 19, 0))
    # Sabado apos 12h
    with pytest.raises(ValueError, match='08:00 às 12:00'):
        validar_janela_domiciliar(datetime(2026, 12, 12, 11, 0), datetime(2026, 12, 12, 13, 0))


def test_ponto_valida_horario_customizado_e_categorias(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    emp = Empresa('emp-1', 'Eco', 'eco@ecotech.com', '11222333000181', 'Eco')
    dados.salvar_empresa(emp, 'hash')
    ponto = PontoColeta('pt-1', 'Ponto Shopping', 'Av. Central, 10', -23.5, -46.6, 500.0)
    dados.salvar_ponto(ponto)
    dados.vincular_empresa_a_ponto(ponto.id, emp.id)

    horarios = normalizar_horario_funcionamento([
        {'dia_semana': 1, 'inicio': '10:00', 'fim': '20:00'},
        {'dia_semana': 6, 'inicio': '12:00', 'fim': '16:00'},
    ])
    categorias = normalizar_categorias_aceitas(['celular', 'computador'])
    dados.atualizar_config_ponto_empresa(ponto.id, emp.id, horarios, categorias)

    cfg = dados.buscar_config_ponto(ponto.id)
    assert len(cfg['horario_funcionamento']) == 2
    assert cfg['categorias_aceitas'] == ['celular', 'computador']

    # Domingo 13:00-15:00 permitido porque o ponto abriu domingo 12:00-16:00
    validar_janela_ponto(
        datetime(2026, 12, 13, 13, 0),
        datetime(2026, 12, 13, 15, 0),
        cfg['horario_funcionamento'],
    )
    # Segunda bloqueada porque o ponto nao abre segunda
    with pytest.raises(ValueError, match='não funciona em Segunda'):
        validar_janela_ponto(
            datetime(2026, 12, 7, 11, 0),
            datetime(2026, 12, 7, 12, 0),
            cfg['horario_funcionamento'],
        )
    # Terca fora do horario 10:00-20:00
    with pytest.raises(ValueError, match='fora do funcionamento'):
        validar_janela_ponto(
            datetime(2026, 12, 8, 8, 0),
            datetime(2026, 12, 8, 10, 0),
            cfg['horario_funcionamento'],
        )
    assert categoria_aceita_no_ponto('celular', cfg['categorias_aceitas']) is True
    assert categoria_aceita_no_ponto('eletrodomestico', cfg['categorias_aceitas']) is False


def test_servico_agendamento_validar_respeita_tipo_coleta():
    agora = datetime(2026, 12, 7, 7, 0)
    ServicoAgendamento.validar(
        datetime(2026, 12, 7, 9, 0),
        datetime(2026, 12, 7, 11, 0),
        agora=agora,
        tipo_coleta='domiciliar',
    )
    with pytest.raises(ValueError, match='08:00 às 18:00'):
        ServicoAgendamento.validar(
            datetime(2026, 12, 7, 19, 0),
            datetime(2026, 12, 7, 20, 0),
            agora=agora,
            tipo_coleta='domiciliar',
        )
