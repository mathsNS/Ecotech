"""Testes de domínio/persistência para cancelamento, desistência com redespacho e no-show."""

from datetime import datetime, timedelta

import pytest

from ecotech.application.despacho import ServicoDespacho
from ecotech.application.elegibilidade import DemandaColeta
from ecotech.application.excecoes_operacionais import ServicoExcecoesOperacionais
from ecotech.application.services import ServicoBaseOperacional
from ecotech.domain.descarte import ItemDescarte, PontoColeta, SolicitacaoDescarte
from ecotech.domain.dispositivos import Celular
from ecotech.domain.logistica import Coordenadas
from ecotech.domain.usuarios import Administrador, Cidadao, Empresa
from ecotech.infrastructure.persistence.dados import Dados


def _novo_banco(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    return Dados()


def _criar_empresa_com_base(dados, emp_id, nome, cnpj, lat, lon):
    emp = Empresa(emp_id, nome, f'{emp_id}@ecotech.com', cnpj, nome)
    dados.salvar_empresa(emp, 'hash')
    servico_base = ServicoBaseOperacional(dados)
    base = servico_base.criar(
        emp_id,
        {
            'nome': f'Base {nome}',
            'endereco': 'Av. Paulista, 1000',
            'latitude': lat,
            'longitude': lon,
            'raio_atendimento_km': 25.0,
            'capacidade_kg': 200.0,
            'realiza_coleta_domiciliar': True,
        },
    )
    return emp, base


def _criar_solicitacao_domiciliar(dados, sol_id, cidadao, peso_kg=4.0, agora=None):
    agora = agora or datetime(2026, 12, 1, 10, 0, 0)
    sol = SolicitacaoDescarte(sol_id, cidadao)
    disp = Celular(f'd-{sol_id}', 'Celular', peso_kg, 'Marca', 'Modelo')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])
    dados.atualizar_detalhes_coleta(
        sol.id, 'domiciliar', 'Av. Paulista, 1200', cidadao.nome,
        (agora + timedelta(days=1)).isoformat(timespec='seconds'),
    )
    dados.atualizar_localizacao_coleta(sol.id, -23.5614, -46.6559, 'cep')
    dados.registrar_janela_agendamento(
        sol.id, cidadao.id,
        (agora + timedelta(days=1)).isoformat(timespec='seconds'),
        (agora + timedelta(days=1, hours=2)).isoformat(timespec='seconds'),
        agora.isoformat(timespec='seconds'),
    )
    return sol


def test_cancelamento_cidadao_em_ponto_libera_capacidade_e_notifica_empresa(tmp_path, monkeypatch):
    dados = _novo_banco(tmp_path, monkeypatch)
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    emp = Empresa('emp-1', 'Recicla A', 'emp1@ecotech.com', '11222333000181', 'Recicla A')
    dados.salvar_cidadao(cid, 'hash')
    dados.salvar_empresa(emp, 'hash')

    ponto = PontoColeta('pt-1', 'Ponto Centro', 'Rua A, 10', -23.56, -46.65, 100.0)
    ponto.adicionar_ocupacao(5.0)
    dados.salvar_ponto(ponto)
    dados.vincular_empresa_a_ponto(ponto.id, emp.id)

    sol = SolicitacaoDescarte('sol-ponto-1', cid, ponto_coleta=ponto)
    disp = Celular('d-1', 'Celular', 5.0, 'Samsung', 'S20')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])

    svc = ServicoExcecoesOperacionais(dados)
    res = svc.cancelar(sol.id, cid.id, 'cidadao', 'Mudanca de planos')

    assert res['estado'] == 'Cancelado'
    assert res['peso_liberado_kg'] == pytest.approx(5.0)
    assert dados.buscar_solicitacao(sol.id)['estado'] == 'CANCELADO'
    assert dados.buscar_ponto_coleta(ponto.id)['ocupacao_atual_kg'] == pytest.approx(0.0)
    notifs = dados.buscar_notificacoes_usuario(emp.id)
    assert any('cancelada' in n['mensagem'].lower() for n in notifs)
    ocorrencias = svc.listar_ocorrencias(sol.id)
    assert len(ocorrencias) == 1
    assert ocorrencias[0]['tipo'] == 'CANCELAMENTO_CIDADAO'


def test_cancelamento_cidadao_bloqueado_apos_coletado(tmp_path, monkeypatch):
    dados = _novo_banco(tmp_path, monkeypatch)
    cid = Cidadao('cid-1', 'Maria', 'maria@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, 'hash')
    sol = SolicitacaoDescarte('sol-coletado', cid)
    dados.salvar_solicitacao(sol)
    dados.atualizar_solicitacao(sol.id, 'COLETADO')

    svc = ServicoExcecoesOperacionais(dados)
    with pytest.raises(ValueError, match='antes da coleta'):
        svc.cancelar(sol.id, cid.id, 'cidadao', 'Desisti')


def test_desistencia_empresa_redespacha_ate_duas_vezes_e_alerta_admin_ao_esgotar(tmp_path, monkeypatch):
    dados = _novo_banco(tmp_path, monkeypatch)
    agora = datetime(2026, 12, 1, 10, 0, 0)
    adm = Administrador('adm-1', 'Admin', 'adm@ecotech.com')
    cid = Cidadao('cid-1', 'Ana', 'ana@ecotech.com', '52998224725')
    dados.salvar_administrador(adm, 'hash')
    dados.salvar_cidadao(cid, 'hash')

    emp1, _ = _criar_empresa_com_base(dados, 'emp-1', 'Empresa 1', '11222333000181', -23.561, -46.655)
    emp2, _ = _criar_empresa_com_base(dados, 'emp-2', 'Empresa 2', '11444777000161', -23.562, -46.656)
    emp3, _ = _criar_empresa_com_base(dados, 'emp-3', 'Empresa 3', '04252011000110', -23.563, -46.657)

    sol = _criar_solicitacao_domiciliar(dados, 'sol-dom-1', cid, peso_kg=4.0, agora=agora)
    despacho = ServicoDespacho(dados)
    demanda = DemandaColeta(Coordenadas(-23.5614, -46.6559), frozenset({'celular'}), 4.0, agora + timedelta(days=1), 'Paulista')
    ativas = despacho.criar_ofertas(sol.id, demanda, agora=agora)
    assert len(ativas) >= 1

    # Primeira empresa que recebeu oferta aceita e depois desiste -> redespacho #1 exclui essa empresa
    primeira_emp = ativas[0]['empresa_id']
    despacho.aceitar(ativas[0]['id'], primeira_emp, agora=agora + timedelta(minutes=1))
    svc = ServicoExcecoesOperacionais(dados, servico_despacho=despacho)
    res1 = svc.desistir_empresa(sol.id, primeira_emp, 'Caminhao em manutencao', agora=agora + timedelta(minutes=5))
    assert res1['status_redespacho'] == 'redespachado'
    assert res1['redespachos_count'] == 1
    assert despacho.listar_ofertas_ativas(primeira_emp) == []

    # Segunda empresa elegivel recebe a oferta do redespacho #1, aceita e desiste -> redespacho #2
    restantes_1 = [e.id for e in (emp1, emp2, emp3) if e.id != primeira_emp]
    ofertas_r1 = [o for eid in restantes_1 for o in despacho.listar_ofertas_ativas(eid)]
    assert len(ofertas_r1) == 1
    segunda_emp = next(eid for eid in restantes_1 if despacho.listar_ofertas_ativas(eid))
    despacho.aceitar(ofertas_r1[0]['id'], segunda_emp, agora=agora + timedelta(minutes=6))
    conversa = dados.conn.execute(
        "SELECT empresa_id, encerrada_em FROM conversa_solicitacao WHERE solicitacao_id = ?",
        (sol.id,),
    ).fetchone()
    assert conversa['empresa_id'] == segunda_emp
    assert conversa['encerrada_em'] is None

    res2 = svc.desistir_empresa(sol.id, segunda_emp, 'Sem motorista hoje', agora=agora + timedelta(minutes=10))
    assert res2['status_redespacho'] == 'redespachado'
    assert res2['redespachos_count'] == 2
    assert despacho.listar_ofertas_ativas(primeira_emp) == []
    assert despacho.listar_ofertas_ativas(segunda_emp) == []

    # Terceira empresa aceita e desiste -> limite de 2 redespachos atingido, alerta Admin!
    terceira_emp = next(eid for eid in restantes_1 if eid != segunda_emp)
    ofertas_r2 = despacho.listar_ofertas_ativas(terceira_emp)
    assert len(ofertas_r2) == 1
    despacho.aceitar(ofertas_r2[0]['id'], terceira_emp, agora=agora + timedelta(minutes=12))
    res3 = svc.desistir_empresa(sol.id, terceira_emp, 'Imprevisto operacional', agora=agora + timedelta(minutes=15))
    assert res3['deve_redespachar'] is False
    assert res3['status_redespacho'] == 'limite_atingido'
    assert dados.buscar_solicitacao(sol.id)['despacho_esgotado_em'] is not None
    notifs_adm = dados.buscar_notificacoes_usuario(adm.id)
    assert any('limite de redespachos' in n['mensagem'].lower() for n in notifs_adm)


def test_noshow_reabre_agendamento_e_notifica_contraparte(tmp_path, monkeypatch):
    dados = _novo_banco(tmp_path, monkeypatch)
    agora = datetime(2026, 12, 1, 10, 0, 0)
    cid = Cidadao('cid-1', 'Carlos', 'carlos@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, 'hash')
    emp1, _ = _criar_empresa_com_base(dados, 'emp-1', 'Empresa 1', '11222333000181', -23.561, -46.655)
    sol = _criar_solicitacao_domiciliar(dados, 'sol-noshow', cid, agora=agora)

    despacho = ServicoDespacho(dados)
    demanda = DemandaColeta(Coordenadas(-23.5614, -46.6559), frozenset({'celular'}), 4.0, agora + timedelta(days=1), 'Paulista')
    ativas = despacho.criar_ofertas(sol.id, demanda, agora=agora)
    despacho.aceitar(ativas[0]['id'], emp1.id, agora=agora + timedelta(minutes=1))
    dados.aceitar_agendamento(sol.id, emp1.id, (agora + timedelta(minutes=2)).isoformat(timespec='seconds'))
    assert dados.buscar_agendamento(sol.id)['status'] == 'AGENDADO'

    svc = ServicoExcecoesOperacionais(dados, servico_despacho=despacho)
    res = svc.registrar_noshow(sol.id, emp1.id, 'empresa', 'Ninguem atendeu no endereco', agora=agora + timedelta(days=1, hours=1))
    assert res['noshow_count'] == 1
    assert res['reagendamento_liberado'] is True
    assert dados.buscar_agendamento(sol.id)['status'] == 'AGUARDANDO_AGENDAMENTO'
    notifs_cid = dados.buscar_notificacoes_usuario(cid.id)
    assert any('ausência' in n['mensagem'].lower() for n in notifs_cid)
