"""Testes unitários de cadastro operacional ambiental, prontidão de MTR, SINIR e PDF."""

import sqlite3
from datetime import date, timedelta

import pytest

from ecotech.domain.descarte import ItemDescarte, PontoColeta, SolicitacaoDescarte
from ecotech.domain.dispositivos import Celular
from ecotech.domain.usuarios import Cidadao, Empresa
from ecotech.infrastructure.pdf import gerar_mtr
from ecotech.infrastructure.persistence.dados import Dados


@pytest.fixture
def dados(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'mtr_operacional.db')
    orig = sqlite3.connect
    monkeypatch.setattr(
        'ecotech.infrastructure.persistence.dados.sqlite3.connect',
        lambda path, **kwargs: orig(db_path, **kwargs),
    )
    return Dados()


def _criar_empresa(dados, emp_id='emp-mtr'):
    emp = Empresa(emp_id, 'EcoRecicla', f'{emp_id}@eco.com', '11222333000181', 'EcoRecicla LTDA')
    dados.salvar_empresa(emp)
    return emp


def _criar_solicitacao(dados, emp, sol_id='sol-mtr-1', estado='Finalizada'):
    cid = Cidadao('cid-mtr', 'Joao Gerador', 'joao@cid.com', '12345678909')
    dados.salvar_cidadao(cid)
    ponto = PontoColeta('pt-mtr', 'Ponto Eco', 'Rua Eco, 10', -7.21, -39.31, 100.0)
    dados.salvar_ponto(ponto)
    dados.vincular_empresa_a_ponto(ponto.id, emp.id)
    sol = SolicitacaoDescarte(sol_id, cid, ponto)
    sol.adicionar_item(ItemDescarte(Celular('c-1', 'Smartphone', 0.5), 2))
    dados.salvar_solicitacao(sol)
    with dados.conn:
        dados.conn.execute(
            "UPDATE solicitacao_descarte SET estado = ? WHERE id = ?",
            (estado, sol.id),
        )
    return sol


def test_prontidao_mtr_detecta_pendencias_e_licenca_vencida(dados):
    emp = _criar_empresa(dados)
    res_vazio = dados.avaliar_prontidao_mtr(emp.id)
    assert res_vazio['pronto'] is False
    assert res_vazio['status'] == 'rascunho'
    assert len(res_vazio['pendencias']) >= 5

    ontem = (date.today() - timedelta(days=1)).isoformat()
    res_venc = dados.salvar_cadastro_operacional(emp.id, {
        'responsavel_tecnico': 'Eng. Ana',
        'cargo_responsavel': 'Engenheira Ambiental',
        'telefone_operacional': '(88) 99999-0000',
        'licenca_ambiental_numero': 'LO-2025-001',
        'licenca_ambiental_validade': ontem,
        'frota': [{'placa': 'ABC1D23', 'modelo': 'Fiorino'}],
        'motoristas': [{'nome': 'Carlos Silva', 'cpf': '11122233344'}],
        'destinador_nome': 'EcoRecicla Destino LTDA',
        'destinador_cnpj': '11222333000181',
        'destinador_licenca': 'LO-DEST-99',
    })
    assert res_venc['pronto'] is False
    assert res_venc['licenca_vencida'] is True

    futuro = (date.today() + timedelta(days=365)).isoformat()
    res_ok = dados.salvar_cadastro_operacional(emp.id, {
        'licenca_ambiental_validade': futuro,
    })
    assert res_ok['pronto'] is True
    assert res_ok['status'] == 'pronto'
    assert res_ok['pendencias'] == []


def test_protocolo_sinir_exige_finalizacao_e_pdf_reflete_rascunho_vs_pronto(dados):
    emp = _criar_empresa(dados)
    sol = _criar_solicitacao(dados, emp, estado='Agendada')

    with pytest.raises(ValueError, match='finalizacao'):
        dados.registrar_protocolo_sinir(sol.id, 'SINIR-2026-0001', empresa_id=emp.id)

    with dados.conn:
        dados.conn.execute(
            "UPDATE solicitacao_descarte SET estado = 'Finalizada' WHERE id = ?",
            (sol.id,),
        )

    # PDF em modo rascunho
    pront_rascunho = dados.avaliar_prontidao_mtr(emp.id)
    pdf_rascunho = gerar_mtr(sol, pront_rascunho['cadastro'], pront_rascunho)
    assert pdf_rascunho.startswith(b'%PDF')
    assert len(pdf_rascunho) > 1000

    # Completa cadastro + SINIR
    futuro = (date.today() + timedelta(days=180)).isoformat()
    pront_ok = dados.salvar_cadastro_operacional(emp.id, {
        'responsavel_tecnico': 'Eng. Ana',
        'telefone_operacional': '(88) 99999-0000',
        'licenca_ambiental_numero': 'LO-2026-010',
        'licenca_ambiental_validade': futuro,
        'frota': [{'placa': 'XYZ9K88', 'modelo': 'HR'}],
        'motoristas': [{'nome': 'Joao Motorista', 'cpf': '99988877766'}],
        'destinador_nome': 'EcoDestino SA',
        'destinador_cnpj': '11222333000181',
        'destinador_licenca': 'LO-DEST-2026',
    })
    sinir = dados.registrar_protocolo_sinir(sol.id, 'SINIR-2026-9988', empresa_id=emp.id)
    assert sinir['mtr_status'] == 'emitido_sinir'
    assert sinir['mtr_protocolo_sinir'] == 'SINIR-2026-9988'

    pdf_formal = gerar_mtr(sol, pront_ok['cadastro'], pront_ok, sinir['mtr_protocolo_sinir'])
    assert pdf_formal.startswith(b'%PDF')
    assert len(pdf_formal) > 1000
