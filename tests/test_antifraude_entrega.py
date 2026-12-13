"""Testes de comprovação antifraude na entrega (QR Code + código contingência + foto obrigatória, regra 0.2)."""

from datetime import datetime, timedelta

import pytest

from ecotech.domain.descarte import ItemDescarte, PontoColeta, SolicitacaoDescarte
from ecotech.domain.dispositivos import Celular
from ecotech.domain.usuarios import Cidadao, Empresa
from ecotech.infrastructure.persistence.dados import Dados


def _setup_entrega(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    emp = Empresa('emp-1', 'EcoColeta', 'emp@ecotech.com', '11222333000181', 'EcoColeta')
    dados.salvar_cidadao(cid, 'hash')
    dados.salvar_empresa(emp, 'hash')
    ponto = PontoColeta('pt-1', 'Ponto Sul', 'Rua B, 20', -23.5, -46.6, 500.0)
    dados.salvar_ponto(ponto)
    dados.vincular_empresa_a_ponto(ponto.id, emp.id)

    sol = SolicitacaoDescarte('sol-qr-1', cid, ponto_coleta=ponto)
    disp = Celular('d-1', 'Smartphone', 1.0, 'Apple', 'iPhone')
    sol.adicionar_item(ItemDescarte(disp, 1))
    dados.salvar_dispositivo(disp)
    dados.salvar_solicitacao(sol)
    dados.salvar_itens_descarte(sol.id, sol.itens[0])
    dados.registrar_peso_estimado(sol.id, 1.0, True)

    inicio = datetime(2026, 12, 8, 10, 0, 0)
    fim = datetime(2026, 12, 8, 12, 0, 0)
    dados.registrar_janela_agendamento(
        sol.id, cid.id, inicio.isoformat(), fim.isoformat(), '2026-12-07T09:00:00'
    )
    return dados, cid, emp, sol, inicio


def test_qr_exige_foto_valida_janela_e_confirma_bilateralmente(tmp_path, monkeypatch):
    dados, cid, emp, sol, inicio = _setup_entrega(tmp_path, monkeypatch)
    comp = dados.obter_ou_gerar_comprovante_entrega(sol.id, segredo='segredo-qr', agora='2026-12-07T10:00:00')
    assert comp['token_qr'].startswith('ECOTECH:')
    assert comp['codigo_contingencia'].startswith('ECO-')

    # Sem foto -> bloqueia
    with pytest.raises(ValueError, match='foto'):
        dados.confirmar_entrega_antifraude(
            sol.id, emp.id, comp['token_qr'], foto_entrega_id=None,
            agora=inicio.isoformat(),
        )

    dados.salvar_foto_solicitacao('foto-ent-1', sol.id, 'entrega.jpg', 'image/jpeg', b'img', inicio.isoformat())

    # Fora da janela (2 horas antes) -> bloqueia
    with pytest.raises(ValueError, match='janela operacional'):
        dados.confirmar_entrega_antifraude(
            sol.id, emp.id, comp['token_qr'], foto_entrega_id='foto-ent-1',
            agora=(inicio - timedelta(hours=2)).isoformat(),
        )

    # Codigo errado -> bloqueia
    with pytest.raises(ValueError, match='inválido'):
        dados.confirmar_entrega_antifraude(
            sol.id, emp.id, 'ECO-WRONG1', foto_entrega_id='foto-ent-1',
            agora=inicio.isoformat(),
        )

    for foto, peso, mensagem in [('inexistente', 1, 'Foto'), ('foto-ent-1', 1.2, 'justificativa')]:
        with pytest.raises(ValueError, match=mensagem):
            dados.confirmar_entrega_antifraude(
                sol.id, emp.id, comp['token_qr'], foto_entrega_id=foto,
                peso_aferido_kg=peso, agora=inicio.isoformat(),
            )
        atual = dados.buscar_solicitacao(sol.id)
        assert atual['estado'] == 'SOLICITADO'
        assert not atual['entrega_token_usado_em']
        assert not dados.listar_historico_pesagem(sol.id)

    # Codigo de contingencia valido dentro da margem (-15 min) + foto + peso -> confirma!
    res = dados.confirmar_entrega_antifraude(
        sol.id, emp.id, comp['codigo_contingencia'].lower().replace('-', ''),
        foto_entrega_id='foto-ent-1',
        peso_aferido_kg=1.05,
        agora=(inicio - timedelta(minutes=15)).isoformat(),
    )
    assert res['estado'] == 'Coletado'
    assert res['confirmado_cidadao'] is True
    assert res['confirmado_empresa'] is True
    assert res['pesagem']['peso_confirmado_kg'] == pytest.approx(1.05)

    # Reutilizar token -> bloqueia
    with pytest.raises(ValueError):
        dados.confirmar_entrega_antifraude(
            sol.id, emp.id, comp['token_qr'], foto_entrega_id='foto-ent-1',
            agora=inicio.isoformat(),
        )
