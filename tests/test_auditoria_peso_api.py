"""Testes de integração da API para auditoria de peso, foto na balança e disputa (4.3)."""

import io
import sqlite3
from datetime import datetime, timedelta

from ecotech.infrastructure.web import criar_app

PNG_MINIMO = (
    b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01'
    b'\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\xff\xff?'
    b'\x00\x05\xfe\x02\xfeA\x0f\x87\x0b\x00\x00\x00\x00IEND\xaeB`\x82'
)


def _criar_app(tmp_path, monkeypatch):
    db_path = str(tmp_path / 'peso_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-auditoria-peso-32-bytes')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-auditoria-peso-32-bytes-ok')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_api_divergencia_peso_exige_foto_e_disputa_pausa_finalizacao(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')
    h_adm = _login(client, 'administrador', 'admin@ecotech.com', 'admin123')

    ponto_id = client.get('/api/v1/empresa/pontos', headers=h_emp).get_json()['pontos'][0]['id']
    amanha = datetime.now() + timedelta(days=2)
    if amanha.weekday() == 6:
        amanha += timedelta(days=1)

    criada = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'computador',
            'subcategoria': 'notebook_basico',
            'nome': 'Notebook Dell',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '2.0',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert criada.status_code == 201, criada.get_json()
    sol_id = criada.get_json()['id']

    # Divergencia >= 20% sem foto -> 400
    sem_foto = client.post(
        f'/api/v1/operacoes/{sol_id}/peso',
        headers=h_emp,
        json={'peso_kg': '3.5', 'justificativa': 'Fonte pesada'},
    )
    assert sem_foto.status_code == 400
    assert 'foto' in sem_foto.get_json()['erro'].lower()

    # Com justificativa + foto via multipart -> 200
    com_foto = client.post(
        f'/api/v1/operacoes/{sol_id}/peso',
        headers=h_emp,
        data={
            'peso_kg': '3.5',
            'justificativa': 'Notebook com fonte e mochila',
            'foto': (io.BytesIO(PNG_MINIMO), 'balanca.png'),
        },
        content_type='multipart/form-data',
    )
    assert com_foto.status_code == 200, com_foto.get_json()
    assert com_foto.get_json()['divergencia_relevante'] is True
    assert com_foto.get_json()['status_peso'] == 'pendente_aprovacao'

    # Avanca para Coletado -> Em Processamento
    for _ in range(2):
        r = client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
        assert r.status_code == 200, r.get_json()

    # Cidadao contesta peso -> entra em disputa e bloqueia finalizacao
    cont = client.post(
        f'/api/v1/solicitacoes/{sol_id}/peso/responder',
        headers=h_cid,
        json={'decisao': 'contestar', 'motivo': 'A mochila nao era para descartar'},
    )
    assert cont.status_code == 200, cont.get_json()
    assert cont.get_json()['status_peso'] == 'em_disputa'

    bloqueado = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'defeito_leve'},
    )
    assert bloqueado.status_code == 409
    assert 'disputa de peso' in bloqueado.get_json()['erro'].lower()

    # Admin resolve disputa -> desbloqueia finalizacao
    resolucao = client.post(
        f'/api/v1/admin/disputas-peso/{sol_id}/resolver',
        headers=h_adm,
        json={'peso_final_kg': 2.4, 'justificativa': 'Descontado peso da mochila'},
    )
    assert resolucao.status_code == 200, resolucao.get_json()
    assert resolucao.get_json()['status_peso'] == 'resolvido_admin'

    final = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'defeito_leve'},
    )
    assert final.status_code == 200, final.get_json()
    assert final.get_json()['novo_estado'] == 'Reciclado'
