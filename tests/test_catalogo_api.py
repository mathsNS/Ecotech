"""Testes da API de Catálogo de Produtos e Guia de Classificação."""

from __future__ import annotations

import sqlite3

from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'catalogo.db')
    orig_connect = sqlite3.connect
    monkeypatch.setattr(
        'ecotech.infrastructure.persistence.dados.sqlite3.connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'segredo-jwt-catalogo-32-caracteres!')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo: str, credencial: str, senha: str) -> dict[str, str]:
    resp = client.post(
        '/api/v1/auth/login',
        json={'tipo': tipo, 'credencial': credencial, 'senha': senha},
    )
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f"Bearer {resp.get_json()['access_token']}"}


def test_catalogo_expoe_subcategorias_modelos_e_reflete_tabela_oficial(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()

    # Sem token retorna 401
    assert client.get('/api/v1/catalogo').status_code == 401

    hdr_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    hdr_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    hdr_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')

    # Cidadão e Empresa conseguem consultar o catálogo/guia
    r_cid = client.get('/api/v1/catalogo', headers=hdr_cid)
    assert r_cid.status_code == 200
    data = r_cid.get_json()
    assert len(data['subcategorias']) == 12
    assert len(data['modelos']) >= 25
    assert len(data['estados_conservacao']) == 4
    assert 'conferência' in data['aviso_estimativa'].lower()

    assert client.get('/api/v1/catalogo', headers=hdr_emp).status_code == 200

    # Filtro de busca encontra Acer Nitro 5 em notebook_gamer
    r_busca = client.get('/api/v1/catalogo?q=nitro', headers=hdr_cid)
    assert r_busca.status_code == 200
    modelos_nitro = r_busca.get_json()['modelos']
    assert any(
        m['nome'] == 'Acer Nitro 5' and m['subcategoria'] == 'notebook_gamer'
        for m in modelos_nitro
    )

    # Filtro por categoria restringe apenas celulares
    r_cat = client.get('/api/v1/catalogo?categoria=celular', headers=hdr_cid)
    assert r_cat.status_code == 200
    assert all(s['categoria'] == 'celular' for s in r_cat.get_json()['subcategorias'])
    assert all(m['categoria'] == 'celular' for m in r_cat.get_json()['modelos'])

    # Atualização de preço pelo Admin reflete imediatamente no catálogo!
    r_upd = client.patch(
        '/api/v1/admin/precos',
        headers=hdr_adm,
        json={
            'subcategoria': 'notebook_gamer',
            'valor_base': 3500.0,
            'valor_minimo': 75.0,
        },
    )
    assert r_upd.status_code == 200

    r_pos = client.get('/api/v1/catalogo?q=nitro', headers=hdr_cid)
    nitro = next(m for m in r_pos.get_json()['modelos'] if m['nome'] == 'Acer Nitro 5')
    assert nitro['faixa_valores']['funcionando'] == 3500.0
    assert nitro['faixa_valores']['sucata'] == 75.0
    assert nitro['faixa_valores']['defeito_leve'] == 1400.0
