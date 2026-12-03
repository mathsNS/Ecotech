"""Testes de regressão das correções críticas de QA de backend."""

import io
import json
import sqlite3
from datetime import datetime, timedelta
from urllib.error import URLError

import ecotech.infrastructure.persistence.dados as dados_mod
from ecotech.application.geolocalizacao import GeolocalizadorPorCep
from ecotech.infrastructure.web import criar_app

PNG_MINIMO = (
    b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01'
    b'\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\xcf\xc0'
    b'\x00\x00\x03\x01\x01\x00\x18\xdd\x8d\xb0\x00\x00\x00\x00IEND\xaeB`\x82'
)


def _criar_app_isolado(tmp_path, monkeypatch, nome_db='qa_backend.db'):
    db_path = str(tmp_path / nome_db)
    orig_connect = sqlite3.connect
    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_ENV', 'development')
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-qa-backend-32-bytes-ok!!')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-qa-backend-32-bytes-ok!!!!!!')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def _proximo_dia_util():
    d = datetime.now() + timedelta(days=1)
    while d.weekday() >= 5:
        d += timedelta(days=1)
    return d.strftime('%Y-%m-%d')


def test_trava_finalizacao_enquanto_pesagem_divergente_pendente_aprovacao(tmp_path, monkeypatch):
    app = _criar_app_isolado(tmp_path, monkeypatch, 'trava_peso.db')
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    pts = client.get('/api/v1/pontos-coleta', headers=h_cid).get_json()['pontos']
    r_sol = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_dispositivo': 'computador',
            'subcategoria': 'notebook',
            'nome': 'Notebook Trava Peso',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '2.0',
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': pts[0]['id'],
            'data_coleta': _proximo_dia_util(),
            'horario_inicio': '09:00',
            'horario_fim': '11:00',
            'nome_contato': 'João Silva',
        },
        content_type='multipart/form-data',
    )
    assert r_sol.status_code == 201, r_sol.get_json()
    sol_id = r_sol.get_json()['id']

    # Empresa registra peso com divergencia >= 20% (2kg -> 4kg)
    r_peso = client.post(
        f'/api/v1/operacoes/{sol_id}/peso',
        headers=h_emp,
        data={
            'peso_kg': '4.0',
            'justificativa': 'Notebook com dock station e fonte extra',
            'foto': (io.BytesIO(PNG_MINIMO), 'balanca.png'),
        },
        content_type='multipart/form-data',
    )
    assert r_peso.status_code == 200, r_peso.get_json()
    assert r_peso.get_json()['divergencia_relevante'] is True

    # Avanca Solicitado -> Coletado -> Em Processamento
    for _ in range(2):
        r = client.post(f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={})
        assert r.status_code == 200, r.get_json()

    det = client.get(f'/api/v1/operacoes/{sol_id}', headers=h_emp).get_json()
    assert det['aguardando_aprovacao_peso'] is True

    # Tentativa de finalizar ANTES do cidadao responder deve ser bloqueada (409)
    bloqueado = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'funcionando'},
    )
    assert bloqueado.status_code == 409
    assert 'aguardando aprovação' in bloqueado.get_json()['erro'].lower()

    # Cidadao aprova peso -> empresa consegue finalizar
    aprov = client.post(
        f'/api/v1/solicitacoes/{sol_id}/peso/responder',
        headers=h_cid,
        json={'decisao': 'aprovar'},
    )
    assert aprov.status_code == 200, aprov.get_json()

    final = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar',
        headers=h_emp,
        json={'metodo': 'reciclagem', 'estado_produto': 'funcionando'},
    )
    assert final.status_code == 200, final.get_json()
    assert final.get_json()['novo_estado'] == 'Reciclado'

    # Confirma acentuacao correta na linha do tempo
    det_final = client.get(f'/api/v1/operacoes/{sol_id}', headers=h_emp).get_json()
    mensagens = [h['mensagem'] for h in det_final['historico']]
    assert any('Solicitação criada pelo cidadão' in m for m in mensagens)
    assert any('Operação avançou de' in m for m in mensagens)


def test_cep_resiliente_sem_coordenadas_e_fallback_viacep(monkeypatch):
    class _Resp:
        def __init__(self, payload):
            self._payload = payload

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def read(self):
            return json.dumps(self._payload).encode('utf-8')

    # Caso 1: BrasilAPI devolve CEP do interior sem coordinates e Nominatim falha -> usa centroide UF
    def fake_urlopen_sem_coords(req, timeout=5):
        url = req.full_url if hasattr(req, 'full_url') else str(req)
        if 'brasilapi.com.br' in url:
            return _Resp({
                'cep': '63024030',
                'street': 'Rua Rafael Malzoni',
                'neighborhood': 'Triângulo',
                'city': 'Juazeiro do Norte',
                'state': 'CE',
                'location': {'type': 'Point', 'coordinates': {}},
            })
        raise URLError('offline')

    monkeypatch.setattr('ecotech.application.geolocalizacao.urlopen', fake_urlopen_sem_coords)
    geo = GeolocalizadorPorCep()
    res = geo.consultar_cep('63024-030')
    assert res['logradouro'] == 'Rua Rafael Malzoni'
    assert res['cidade'] == 'Juazeiro do Norte'
    assert res['uf'] == 'CE'
    assert res['coordenadas_aproximadas'] is True
    assert isinstance(res['latitude'], float) and isinstance(res['longitude'], float)

    # Caso 2: BrasilAPI cai -> fallback ViaCEP + Nominatim
    def fake_urlopen_viacep(req, timeout=5):
        url = req.full_url if hasattr(req, 'full_url') else str(req)
        if 'brasilapi.com.br' in url:
            raise URLError('brasilapi indisponivel')
        if 'viacep.com.br' in url:
            return _Resp({
                'cep': '63024-030',
                'logradouro': 'Rua Rafael Malzoni',
                'bairro': 'Triângulo',
                'localidade': 'Juazeiro do Norte',
                'uf': 'CE',
            })
        if 'nominatim.openstreetmap.org' in url:
            return _Resp([{'lat': '-7.2131', 'lon': '-39.3152'}])
        raise URLError('unexpected')

    monkeypatch.setattr('ecotech.application.geolocalizacao.urlopen', fake_urlopen_viacep)
    res2 = geo.consultar_cep('63024030')
    assert res2['street'] == 'Rua Rafael Malzoni'
    assert res2['city'] == 'Juazeiro do Norte'
    assert res2['latitude'] == -7.2131
    assert res2['longitude'] == -39.3152


def test_rate_limit_sqlite_persiste_entre_instancias_e_otp_6_digitos(tmp_path, monkeypatch):
    app1 = _criar_app_isolado(tmp_path, monkeypatch, 'rl_multiworker.db')
    c1 = app1.test_client()

    # 5 falhas de login na instancia 1
    for _ in range(5):
        r = c1.post('/api/v1/auth/login', json={
            'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'errada',
        })
        assert r.status_code == 401
        assert r.get_json()['erro'] == 'Credencial ou senha inválidos'

    # Instancia 2 (simulando outro worker Gunicorn no mesmo SQLite) tambem bloqueia com 429
    app2 = _criar_app_isolado(tmp_path, monkeypatch, 'rl_multiworker.db')
    c2 = app2.test_client()
    r_blk = c2.post('/api/v1/auth/login', json={
        'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'cidadao123',
    })
    assert r_blk.status_code == 429

    # Reset de senha gera OTP 6 digitos e acentos corretos + rate limit contra forca bruta
    db = dados_mod.Dados()
    email_joao = db.buscar_usuario_por_cpf('12345678909')['email']
    r_esq = c2.post('/api/v1/auth/esqueci-senha', json={'email': email_joao})
    assert r_esq.status_code == 200
    body = r_esq.get_json()
    assert 'instruções' in body['mensagem']
    assert 'redefinição' in body['mensagem']
    assert len(body['reset_token_dev']) == 6 and body['reset_token_dev'].isdigit()

    for _ in range(5):
        r_err = c2.post('/api/v1/auth/redefinir-senha', json={
            'token': '000000',
            'nova_senha': 'NovaSenha123',
            'nova_senha_confirmacao': 'NovaSenha123',
        })
        assert r_err.status_code == 400
    r_otp_blk = c2.post('/api/v1/auth/redefinir-senha', json={
        'token': body['reset_token_dev'],
        'nova_senha': 'NovaSenha123',
        'nova_senha_confirmacao': 'NovaSenha123',
    })
    assert r_otp_blk.status_code == 429


def test_ordenacao_cronologica_reversa_saques_mistos(tmp_path, monkeypatch):
    app = _criar_app_isolado(tmp_path, monkeypatch, 'saques_ordem.db')
    db = dados_mod.Dados()
    u = db.buscar_usuario_por_cpf('12345678909')
    uid = u['id']

    with db.conn:
        db.conn.execute("DELETE FROM saque WHERE id_usuario = ?", (uid,))
        db.conn.execute("""
            INSERT INTO saque (id, id_usuario, valor, metodo, data, hora, status, titular, criado_em)
            VALUES
              ('sq-antigo', ?, 10.0, 'Pix', '01/11/2026', '09:00', 'pago', 'Joao', ''),
              ('sq-medio',  ?, 20.0, 'Pix', '25/11/2026', '15:30', 'pago', 'Joao', NULL),
              ('sq-novo',   ?, 30.0, 'Pix', '03/12/2026', '08:15', 'pendente', 'Joao', '2026-12-03T08:15:00')
        """, (uid, uid, uid))

    saques = db.buscar_saques_usuario(uid)
    ids = [s['id'] for s in saques]
    assert ids == ['sq-novo', 'sq-medio', 'sq-antigo'], ids
