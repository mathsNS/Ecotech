"""Testes do ledger financeiro em centavos, piso R$ 25, mínimo domiciliar e ciclo de saques Pix (5.1)."""

import pytest

from ecotech.domain.usuarios import Administrador, Cidadao
from ecotech.infrastructure.persistence.dados import Dados
from ecotech.infrastructure.persistence.ledger_repo import (
    centavos_para_reais,
    reais_para_centavos,
)


def test_saque_antigo_sem_reserva_nao_gera_credito_nem_libera_outro_saque(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid', 'Joao', 'joao@example.org', '52998224725')
    dados.salvar_cidadao(cid, 'hash')
    dados.registrar_credito_coleta_ledger(cid.id, 'coleta', 200, 2)
    dados.liquidar_repasse_coleta('coleta', 'empresa')
    dados.registrar_saque_atomico('novo', cid.id, 5, 'Pix', '02/12/2026', '11:00', 'pendente')
    dados.salvar_saque('antigo', cid.id, 5, 'Pix', '01/12/2026', '13:00', 'pendente')
    with pytest.raises(ValueError, match='sem reserva'):
        dados.atualizar_status_saque_admin('antigo', 'adm', 'pagar', protocolo='PIX')
    dados.atualizar_status_saque_admin('antigo', 'adm', 'estornar', motivo='Sem reserva')
    resumo = dados.obter_resumo_ledger_cidadao(cid.id)
    assert resumo['saldo_disponivel_centavos'] == 1500
    assert resumo['saldo_reservado_centavos'] == 500


def test_linha_tempo_agrupa_por_coleta_sem_duplicar_nem_misturar_usuarios(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    dados.salvar_cidadao(Cidadao('cid', 'Joao', 'joao@example.org', '52998224725'))
    dados.salvar_cidadao(Cidadao('outro', 'Ana', 'ana@example.org', '12345678909'))
    dados.registrar_credito_coleta_ledger('outro', 'outra', 450, 3)
    dados.registrar_credito_coleta_ledger('cid', 'sol', 200, 2, agora='2026-12-10T08:45:00')
    dados.registrar_ajuste_override_ledger('cid', 'sol', -100, 'Revisão', '2026-12-10T10:00:00')
    pendente = dados.listar_extrato_carteira_cidadao('cid')
    assert len(pendente['extrato_pendente']) == 1
    item = pendente['extrato_pendente'][0]
    assert item['valor'] == 19
    assert [m['valor'] for m in item['linha_tempo']] == [20, -1]
    dados.liquidar_repasse_coleta('sol', 'empresa', agora='2026-12-11T17:15:00')
    dados.registrar_ajuste_override_ledger('cid', 'sol', 150, 'Revisão', '2026-12-11T18:00:00')
    extrato = dados.listar_extrato_carteira_cidadao('cid')
    assert not extrato['extrato_pendente']
    assert len(extrato['extrato_disponivel']) == 1
    item = extrato['extrato_disponivel'][0]
    assert item['valor'] == 20.5
    assert item['linha_tempo'][2] == {
        'tipo': 'LIBERACAO_REPASSE', 'data': '2026-12-11T17:15:00', 'valor': 19,
    }
    assert [m['valor'] for m in item['linha_tempo']] == [20, -1, 19, 1.5]


def test_conversao_centavos_e_trava_domiciliar():
    assert reais_para_centavos('29.99') == 2999
    assert reais_para_centavos('0,15') == 15
    assert centavos_para_reais(2550) == pytest.approx(25.50)

    ok_peso, _ = Dados.validar_minimo_domiciliar(3.0, 10.0)
    assert ok_peso is True
    ok_valor, _ = Dados.validar_minimo_domiciliar(0.5, 30.0)
    assert ok_valor is True
    ok_baixo, msg = Dados.validar_minimo_domiciliar(1.2, 18.0)
    assert ok_baixo is False
    assert '3 kg' in msg


def test_piso_25_reais_gera_apenas_ecopoints_e_acima_gera_saldo_pendente_ate_liquidacao(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    adm = Administrador('adm-1', 'Admin', 'adm@ecotech.com')
    dados.salvar_cidadao(cid, 'hash')
    dados.salvar_administrador(adm, 'hash')

    # Coleta de sucata R$ 15 (< R$ 25) -> 0 centavos financeiros, mas gera EcoPoints permanentes!
    sucata = dados.registrar_credito_coleta_ledger(cid.id, 'sol-sucata', 15.0, 1.5)
    assert sucata['apenas_ecopoints'] is True
    assert sucata['credito_centavos'] == 0
    assert sucata['ecopoints_creditados'] > 0

    # Coleta de R$ 200 (>= R$ 25) -> R$ 20,00 pendente + EcoPoints permanentes
    boa = dados.registrar_credito_coleta_ledger(cid.id, 'sol-boa', 200.0, 2.0)
    assert boa['apenas_ecopoints'] is False
    assert boa['credito_centavos'] == 2000

    res1 = dados.obter_resumo_ledger_cidadao(cid.id)
    assert res1['saldo_pendente_centavos'] == 2000
    assert res1['saldo_disponivel_centavos'] == 0
    xp_inicial = res1['ecopoints_ledger']
    assert xp_inicial == sucata['ecopoints_creditados'] + boa['ecopoints_creditados']

    # Empresa/Admin liquida o repasse -> saldo pendente migra para disponivel
    liq = dados.liquidar_repasse_coleta('sol-boa', adm.id)
    assert liq['valor_centavos'] == 2000
    res2 = dados.obter_resumo_ledger_cidadao(cid.id)
    assert res2['saldo_pendente_centavos'] == 0
    assert res2['saldo_disponivel_centavos'] == 2000

    # Saque Pix -> reserva saldo sem jamais reduzir EcoPoints permanentes!
    dados.salvar_saque('saq-1', cid.id, 15.0, 'Pix', '30 Nov 2026', '13:00', 'pendente')
    dados.atualizar_dados_saque_pix('saq-1', cid.id, 'joao@pix.com', 15.0)
    res3 = dados.obter_resumo_ledger_cidadao(cid.id)
    assert res3['saldo_disponivel_centavos'] == 500
    assert res3['saldo_reservado_centavos'] == 1500
    assert res3['ecopoints_ledger'] == xp_inicial  # XP permanente preservado!

    # Admin coloca em analise e depois paga com protocolo
    dados.atualizar_status_saque_admin('saq-1', adm.id, 'analisar')
    pago = dados.atualizar_status_saque_admin('saq-1', adm.id, 'pagar', protocolo='E2E123456PIX')
    assert pago['status'] == 'pago'
    assert pago['comprovante_protocolo'] == 'E2E123456PIX'
    res4 = dados.obter_resumo_ledger_cidadao(cid.id)
    assert res4['saldo_reservado_centavos'] == 0
    assert res4['saldo_disponivel_centavos'] == 500

    # Segundo saque de R$ 5 estornado -> devolve R$ 5 ao saldo disponivel
    dados.salvar_saque('saq-2', cid.id, 5.0, 'Pix', '30 Nov 2026', '13:10', 'pendente')
    dados.atualizar_dados_saque_pix('saq-2', cid.id, 'chave-errada', 5.0)
    est = dados.atualizar_status_saque_admin('saq-2', adm.id, 'estornar', motivo='Chave Pix inválida')
    assert est['status'] == 'estornado'
    res5 = dados.obter_resumo_ledger_cidadao(cid.id)
    assert res5['saldo_disponivel_centavos'] == 500
