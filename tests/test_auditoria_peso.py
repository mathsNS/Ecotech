"""Testes de auditoria de peso, divergência >= 20% e contestação/resolução (regra 0.3)."""

import pytest

from ecotech.domain.descarte import ItemDescarte, PontoColeta, SolicitacaoDescarte
from ecotech.domain.dispositivos import Celular
from ecotech.domain.usuarios import Administrador, Cidadao, Empresa
from ecotech.infrastructure.persistence.dados import Dados


def _preparar_solicitacao(tmp_path, monkeypatch, peso_estimado=2.0):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    adm = Administrador('adm-1', 'Admin', 'adm@ecotech.com')
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    emp = Empresa('emp-1', 'Recicla', 'emp@ecotech.com', '11222333000181', 'Recicla')
    dados.salvar_administrador(adm, 'hash')
    dados.salvar_cidadao(cid, 'hash')
    dados.salvar_empresa(emp, 'hash')

    ponto = PontoColeta('pt-1', 'Ponto Central', 'Av. A, 10', -23.5, -46.6, 500.0)
    dados.salvar_ponto(ponto)
    dados.vincular_empresa_a_ponto(ponto.id, emp.id)

    sol = SolicitacaoDescarte('sol-peso-1', cid, ponto_coleta=ponto)
    disp = Celular('d-1', 'Aparelho', peso_estimado, 'Marca', 'Modelo')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])
    dados.registrar_peso_estimado(sol.id, peso_estimado, True)
    return dados, adm, cid, emp, sol


def test_peso_quase_no_limiar_e_foto_de_outra_solicitacao(tmp_path, monkeypatch):
    dados, _, cid, emp, sol = _preparar_solicitacao(tmp_path, monkeypatch, peso_estimado=10)
    outra = SolicitacaoDescarte('outra', cid, ponto_coleta=sol.ponto_coleta)
    dados.salvar_solicitacao(outra)
    dados.salvar_foto_solicitacao('outra-foto', outra.id, 'a.png', 'image/png', b'img', '2026-01-01')
    with pytest.raises(ValueError, match='Foto'):
        dados.registrar_pesagem_auditada(
            sol.id, 12, emp.id, 'empresa', justificativa='Peso', foto_id='outra-foto'
        )
    peso = dados.registrar_pesagem_auditada(sol.id, 11.999, emp.id, 'empresa')
    assert not peso['divergencia_relevante']


def test_divergencia_maior_que_20_exige_justificativa_e_foto_e_preserva_historico(tmp_path, monkeypatch):
    dados, _, cid, emp, sol = _preparar_solicitacao(tmp_path, monkeypatch, peso_estimado=2.0)

    # Sem justificativa -> falha
    with pytest.raises(ValueError, match='justificativa obrigatória'):
        dados.registrar_pesagem_auditada(sol.id, 3.0, emp.id, 'empresa')

    # Com justificativa mas sem foto -> falha
    with pytest.raises(ValueError, match='foto obrigatória'):
        dados.registrar_pesagem_auditada(
            sol.id, 3.0, emp.id, 'empresa', justificativa='Bateria extra pesada'
        )

    # Salva foto e registra -> sucesso + historico imutavel
    dados.salvar_foto_solicitacao('foto-balanca-1', sol.id, 'balanca.jpg', 'image/jpeg', b'abc', '2026-12-01T10:00:00')
    res1 = dados.registrar_pesagem_auditada(
        sol.id, 3.0, emp.id, 'empresa',
        justificativa='Equipamento com fonte pesada',
        foto_id='foto-balanca-1',
        agora='2026-12-01T10:05:00',
    )
    assert res1['divergencia_relevante'] is True
    assert res1['diferenca_percentual'] == pytest.approx(50.0)
    assert res1['status_peso'] == 'pendente_aprovacao'

    # Nova afericao nao sobrescreve a anterior no historico imutavel
    res2 = dados.registrar_pesagem_auditada(
        sol.id, 2.2, emp.id, 'empresa',
        agora='2026-12-01T10:10:00',
    )
    assert res2['divergencia_relevante'] is False
    historico = dados.listar_historico_pesagem(sol.id)
    assert len(historico) == 2
    assert historico[0]['peso_aferido_kg'] == pytest.approx(3.0)
    assert historico[1]['peso_aferido_kg'] == pytest.approx(2.2)


def test_contestacao_cidadao_abre_disputa_e_admin_resolve(tmp_path, monkeypatch):
    dados, adm, cid, emp, sol = _preparar_solicitacao(tmp_path, monkeypatch, peso_estimado=5.0)
    dados.registrar_pesagem_auditada(sol.id, 5.5, emp.id, 'empresa', agora='2026-12-01T10:00:00')

    # Cidadao contesta -> disputa aberta e admin notificado
    cont = dados.responder_pesagem_cidadao(
        sol.id, cid.id, 'contestar', 'Pesei em casa e deu 5.0 kg', agora='2026-12-01T11:00:00'
    )
    assert cont['status_peso'] == 'em_disputa'
    notifs_adm = dados.buscar_notificacoes_usuario(adm.id)
    assert any('disputa de peso' in n['mensagem'].lower() for n in notifs_adm)

    # Admin resolve disputa com justificativa -> adiciona 2a entrada no historico imutavel
    res = dados.resolver_disputa_peso_admin(
        sol.id, adm.id, 5.2, 'Media aferida conforme foto da balanca', agora='2026-12-01T12:00:00'
    )
    assert res['status_peso'] == 'resolvido_admin'
    assert res['peso_confirmado_kg'] == pytest.approx(5.2)
    historico = dados.listar_historico_pesagem(sol.id)
    assert [h['origem'] for h in historico] == ['afericao_empresa', 'resolucao_admin']
