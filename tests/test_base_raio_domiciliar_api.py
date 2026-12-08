"""Testes de raio de coleta domiciliar na Base Operacional e filtro finalizadas."""

from datetime import datetime, timedelta
import sqlite3

from ecotech.application.elegibilidade import DemandaColeta, ServicoElegibilidade
from ecotech.domain.logistica import BaseOperacional, Coordenadas
from ecotech.infrastructure.web import criar_app


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / "base_raio_domiciliar.db")
    original = sqlite3.connect
    monkeypatch.setattr(
        "ecotech.infrastructure.persistence.dados.sqlite3.connect",
        lambda path, **kwargs: original(db_path, **kwargs),
    )
    monkeypatch.setenv("ECOTECH_SEED_DEMO", "true")
    monkeypatch.setenv("ECOTECH_JWT_SECRET", "segredo-jwt-testes-ecotech-32-chars-ok")
    monkeypatch.setattr(
        "ecotech.application.geolocalizacao.GeolocalizadorPorCep.consultar_cep",
        lambda self, cep: {
            "cep": cep,
            "logradouro": "Av. Padre Cícero",
            "bairro": "Centro",
            "cidade": "Juazeiro do Norte",
            "uf": "CE",
            "latitude": -7.213,
            "longitude": -39.315,
        },
    )
    app = criar_app()
    app.config["TESTING"] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post(
        "/api/v1/auth/login",
        json={"tipo": tipo, "credencial": credencial, "senha": senha},
    )
    assert resp.status_code == 200, resp.get_json()
    return {"Authorization": f"Bearer {resp.get_json()['access_token']}"}


def test_elegibilidade_respeita_raio_coleta_domiciliar_especifico():
    base = BaseOperacional(
        id="b1",
        empresa_id="e1",
        nome="Base Juazeiro",
        endereco="Rua A, 10",
        latitude=-7.213,
        longitude=-39.315,
        raio_atendimento_km=30.0,
        raio_coleta_domiciliar_km=10.0,
        capacidade_kg=500.0,
        realiza_coleta_domiciliar=True,
    )
    servico = ServicoElegibilidade()
    agora = datetime(2026, 12, 8, 10, 0)
    # ~15 km ao norte: dentro dos 30 km gerais, mas fora dos 10 km domiciliares
    demanda = DemandaColeta(
        coordenadas=Coordenadas(-7.08, -39.315),
        peso_kg=5.0,
        categorias=frozenset({"computador"}),
        agendada_para=agora + timedelta(hours=2),
    )
    avaliacao = servico.avaliar(base, demanda, agora=agora)
    assert not avaliacao.elegivel
    assert "fora_do_raio" in avaliacao.motivos


def test_api_base_dois_raios_e_filtro_finalizadas(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_emp = _login(client, "empresa", "11222333000181", "empresa123")

    # Cria base com raio geral 30 km e raio domiciliar 12 km
    resp = client.post(
        "/api/v1/empresa/bases",
        headers=h_emp,
        json={
            "nome": "Galpão Triagem Cariri",
            "cep": "63010010",
            "logradouro": "Av. Padre Cícero",
            "numero": "500",
            "bairro": "Centro",
            "cidade": "Juazeiro do Norte",
            "uf": "CE",
            "capacidade_kg": 800,
            "raio_atendimento_km": 30,
            "realiza_coleta_domiciliar": True,
            "raio_coleta_domiciliar_km": 12,
        },
    )
    assert resp.status_code == 201, resp.get_json()
    criada = resp.get_json()
    assert criada["raio_atendimento_km"] == 30.0
    assert criada["raio_coleta_domiciliar_km"] == 12.0

    # Desabilita coleta domiciliar -> raio domiciliar vira None
    patch_resp = client.patch(
        f"/api/v1/empresa/bases/{criada['id']}",
        headers=h_emp,
        json={"realiza_coleta_domiciliar": False},
    )
    assert patch_resp.status_code == 200, patch_resp.get_json()
    atualizada = patch_resp.get_json()
    assert atualizada["realiza_coleta_domiciliar"] is False
    assert atualizada["raio_coleta_domiciliar_km"] is None

    # Filtro de operações finalizadas funciona sem erro
    ops_resp = client.get("/api/v1/operacoes?estado=finalizadas", headers=h_emp)
    assert ops_resp.status_code == 200, ops_resp.get_json()
    body = ops_resp.get_json()
    assert "operacoes" in body
    for op in body["operacoes"]:
        assert op["estado"] in {"Reciclado", "Reutilizado", "Descartado"}
