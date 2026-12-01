"""Testes do modelo econômico anticonluio, piso universal por classe, proposta pré-contato e penalização no ranking (5.2)."""

from datetime import datetime, timedelta

import pytest

from ecotech.application.despacho import ServicoDespacho
from ecotech.application.elegibilidade import BaseElegivel, DemandaColeta
from ecotech.application.ranking import ServicoRanking
from ecotech.application.services import ServicoBaseOperacional
from ecotech.domain.descarte import ItemDescarte, SolicitacaoDescarte
from ecotech.domain.dispositivos import Celular
from ecotech.domain.logistica import BaseOperacional, Coordenadas
from ecotech.domain.usuarios import Administrador, Cidadao, Empresa
from ecotech.infrastructure.persistence.dados import Dados


def test_piso_universal_e_taxa_fixa_com_desconto_por_plano(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, 'hash')
    sol = SolicitacaoDescarte('sol-ant-1', cid)
    disp = Celular('d-1', 'Celular', 2.0, 'Samsung', 'S22')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])

    calc_free = dados.calcular_piso_e_taxa_solicitacao(sol.id, plano='free')
    calc_ent = dados.calcular_piso_e_taxa_solicitacao(sol.id, plano='enterprise')
    assert calc_free['classe'] == 'telefonia'
    assert calc_free['piso_minimo_reais'] == pytest.approx(50.0)  # 2 kg * R$ 25/kg
    assert calc_free['taxa_fixa_reais'] == pytest.approx(8.0)
    assert calc_ent['taxa_fixa_reais'] == pytest.approx(4.8)  # 60% de R$ 8,00


def test_proposta_pre_contato_valida_piso_e_subfaturamento_penaliza_ranking(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    agora = datetime(2026, 12, 1, 10, 0, 0)
    adm = Administrador('adm-1', 'Admin', 'adm@ecotech.com')
    cid = Cidadao('cid-1', 'Ana', 'ana@ecotech.com', '52998224725')
    emp = Empresa('emp-1', 'EcoColeta', 'emp@ecotech.com', '11222333000181', 'EcoColeta')
    dados.salvar_administrador(adm, 'hash')
    dados.salvar_cidadao(cid, 'hash')
    dados.salvar_empresa(emp, 'hash')
    ServicoBaseOperacional(dados).criar(emp.id, {
        'nome': 'Base 1', 'endereco': 'Av. Paulista, 100',
        'latitude': -23.56, 'longitude': -46.65,
        'raio_atendimento_km': 25.0, 'capacidade_kg': 500.0,
        'realiza_coleta_domiciliar': True,
    })

    sol = SolicitacaoDescarte('sol-prop-1', cid)
    disp = Celular('d-1', 'Smartphone', 2.0, 'Apple', 'iPhone')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])
    dados.atualizar_detalhes_coleta(sol.id, 'domiciliar', 'Av. Paulista, 200', 'Ana', (agora + timedelta(days=1)).isoformat())
    dados.atualizar_localizacao_coleta(sol.id, -23.561, -46.651, 'cep')

    despacho = ServicoDespacho(dados)
    demanda = DemandaColeta(Coordenadas(-23.561, -46.651), frozenset({'celular'}), 2.0, agora + timedelta(days=1), 'SP')
    ativas = despacho.criar_ofertas(sol.id, demanda, agora=agora)
    oferta_id = ativas[0]['id']

    # Proposta abaixo do piso (R$ 50) -> rejeitada
    with pytest.raises(ValueError, match='abaixo do piso universal'):
        dados.registrar_proposta_oferta(oferta_id, emp.id, 30.0)

    # Proposta >= piso -> gravada com snapshot imutavel
    prop = dados.registrar_proposta_oferta(oferta_id, emp.id, 200.0)
    assert prop['valor_proposto_reais'] == pytest.approx(200.0)
    assert prop['conta_pagar_empresa_reais'] == pytest.approx(208.0)

    # Empresa derruba valor na porta de R$ 200 para R$ 100 (-50%) -> dispara alerta e penaliza ranking!
    alerta = dados.avaliar_subfaturamento_e_penalizar(sol.id, emp.id, 100.0)
    assert alerta['alerta'] is True
    assert len(dados.listar_alertas_subfaturamento()) == 1

    row_emp = dados.conn.execute("SELECT penalidade_ranking FROM empresa WHERE id_usuario = ?", (emp.id,)).fetchone()
    assert float(row_emp['penalidade_ranking']) == pytest.approx(0.08)

    # ServicoRanking rebaixa empresa penalizada frente a concorrente identica sem penalidade
    b_penalizada = BaseOperacional('b1', emp.id, 'B1', 'End 1', -23.56, -46.65, 25, 500, penalidade_ranking=0.16)
    b_limpa = BaseOperacional('b2', 'emp-2', 'B2', 'End 2', -23.56, -46.65, 25, 500, penalidade_ranking=0.0)
    ranking = ServicoRanking().ordenar([BaseElegivel(b_penalizada, 1.0), BaseElegivel(b_limpa, 1.0)])
    assert ranking[0].base_id == 'b2'
    assert ranking[1].base_id == 'b1'
    assert ranking[1].score < ranking[0].score
