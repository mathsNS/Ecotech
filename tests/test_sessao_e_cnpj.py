"""Testes de refresh token (30d), revogação, recuperação de senha e CNPJ alfanumérico (4.5)."""

import pytest
from werkzeug.security import check_password_hash, generate_password_hash

from ecotech.application.services import _validar_cnpj
from ecotech.domain.usuarios import Cidadao, Empresa
from ecotech.infrastructure.persistence.dados import Dados


def test_cnpj_alfanumerico_rfb_2026_valido_e_invalido():
    # Exemplo oficial da RFB para CNPJ alfanumerico: 12ABC34501DE35
    assert _validar_cnpj('12ABC34501DE35') is True
    assert _validar_cnpj('12abc34501de35') is True
    assert _validar_cnpj('11222333000181') is True
    assert _validar_cnpj('12ABC34501DE36') is False
    assert _validar_cnpj('AAAAAAAAAAAA00') is False

    emp = Empresa('emp-alfa', 'Tech Alfa', 'alfa@ecotech.com', '12abc34501de35', 'Tech Alfa LTDA')
    assert emp.cnpj == '12ABC34501DE35'

    with pytest.raises(ValueError, match='CNPJ'):
        Empresa('emp-bad', 'Bad', 'bad@ecotech.com', '12ABC34501DE99', 'Bad LTDA')


def test_refresh_token_rotacao_reuso_e_revogacao(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Joao', 'joao@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, generate_password_hash('senha123'))

    assert dados.obter_token_version(cid.id) == 1
    emitido = dados.criar_refresh_token(cid.id, dias_validade=30, agora='2026-12-01T10:00:00')
    raw1 = emitido['refresh_token']

    # Rotaciona token -> gera novo e revoga antigo
    rot = dados.rotacionar_refresh_token(raw1, agora='2026-12-02T10:00:00')
    raw2 = rot['refresh_token']
    assert raw2 != raw1
    assert rot['usuario_id'] == cid.id

    # Reuso do token antigo (replay) -> bloqueia e incrementa token_version (revoga tudo)
    with pytest.raises(PermissionError, match='revogado'):
        dados.rotacionar_refresh_token(raw1, agora='2026-12-02T10:05:00')
    assert dados.obter_token_version(cid.id) == 2

    # O token novo tambem foi revogado por seguranca
    with pytest.raises(PermissionError, match='revogado'):
        dados.rotacionar_refresh_token(raw2, agora='2026-12-02T10:06:00')


def test_perfil_revoga_refresh_e_codigos_pendentes_ao_trocar_senha(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Maria', 'maria@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, generate_password_hash('antiga123'))
    refresh = dados.criar_refresh_token(cid.id)['refresh_token']
    reset = dados.criar_token_reset_senha(cid.email)['token']
    nova = generate_password_hash('nova1234')
    dados.atualizar_usuario(cid.id, cid.nome, cid.email, nova, versao_esperada=1)

    assert dados.obter_token_version(cid.id) == 2
    with pytest.raises(PermissionError):
        dados.atualizar_usuario(cid.id, 'Outro nome', cid.email, versao_esperada=1)
    with pytest.raises(PermissionError, match='revogado'):
        dados.rotacionar_refresh_token(refresh)
    with pytest.raises(ValueError, match='utilizado'):
        dados.consumir_token_reset_senha(reset, 'invalido')
    assert dados.buscar_usuario(cid.id)['password_hash'] == nova


def test_reset_de_senha_consumo_unico_e_revogacao_de_sessoes(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    dados = Dados()
    cid = Cidadao('cid-1', 'Maria', 'maria@ecotech.com', '52998224725')
    dados.salvar_cidadao(cid, generate_password_hash('antiga123'))
    rt = dados.criar_refresh_token(cid.id, agora='2026-12-01T10:00:00')

    # Email inexistente retorna None sem vazar
    assert dados.criar_token_reset_senha('naoexiste@ecotech.com') is None

    reset = dados.criar_token_reset_senha('maria@ecotech.com', agora='2026-12-01T10:00:00')
    assert reset is not None

    uid = dados.consumir_token_reset_senha(
        reset['token'],
        generate_password_hash('NovaSenha@2026'),
        agora='2026-12-01T10:15:00',
    )
    assert uid == cid.id
    row = dados.buscar_usuario(cid.id)
    assert check_password_hash(row['password_hash'], 'NovaSenha@2026')
    assert dados.obter_token_version(cid.id) == 2

    # Refresh token antigo foi revogado na troca de senha
    with pytest.raises(PermissionError):
        dados.rotacionar_refresh_token(rt['refresh_token'], agora='2026-12-01T10:20:00')

    # Token de reset nao pode ser reutilizado
    with pytest.raises(ValueError, match='já foi utilizado'):
        dados.consumir_token_reset_senha(
            reset['token'],
            generate_password_hash('Outra123'),
            agora='2026-12-01T10:20:00',
        )
