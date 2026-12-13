"""Testes de integração da API para QR Code de entrega e confirmação bilateral com foto (4.4)."""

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
    db_path = str(tmp_path / 'qr_entrega_api.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 'segredo-teste-qr-entrega-32-bytes-ok')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'jwt-teste-qr-entrega-32-bytes-ok')
    app = criar_app()
    app.config['TESTING'] = True
    return app


def _login(client, tipo, credencial, senha):
    resp = client.post('/api/v1/auth/login', json={
        'tipo': tipo, 'credencial': credencial, 'senha': senha,
    })
    assert resp.status_code == 200, resp.get_json()
    return {'Authorization': f'Bearer {resp.get_json()["access_token"]}'}


def test_api_qr_entrega_bloqueia_empresa_e_confirma_bilateralmente_com_foto(tmp_path, monkeypatch):
    app = _criar_app(tmp_path, monkeypatch)
    client = app.test_client()
    h_cid = _login(client, 'cidadao', '12345678909', 'cidadao123')
    h_emp = _login(client, 'empresa', '11222333000181', 'empresa123')

    ponto_id = client.get('/api/v1/empresa/pontos', headers=h_emp).get_json()['pontos'][0]['id']
    agora = datetime.now()
    # Criar solicitacao com janela dentro dos proximos minutos (ou atualizar janela no banco para janela atual)
    amanha = agora + timedelta(days=2)
    if amanha.weekday() == 6:
        amanha += timedelta(days=1)

    criada = client.post(
        '/api/v1/solicitacoes',
        headers=h_cid,
        data={
            'tipo_coleta': 'entrega_ponto',
            'ponto_id': ponto_id,
            'tipo_dispositivo': 'celular',
            'subcategoria': 'smartphone_medio',
            'nome': 'iPhone 13',
            'ano_fabricacao': '2022',
            'quantidade': '1',
            'peso_kg': '0.3',
            'data_coleta': amanha.strftime('%Y-%m-%d'),
            'horario_inicio': '10:00',
            'horario_fim': '12:00',
        },
        content_type='multipart/form-data',
    )
    assert criada.status_code == 201, criada.get_json()
    sol_id = criada.get_json()['id']

    # Ajusta janela para o momento atual simulando que chegou o horario combinado
    import ecotech.infrastructure.persistence.dados as dados_mod
    db = dados_mod.Dados()
    ini_now = (agora - timedelta(minutes=5)).isoformat(timespec='seconds')
    fim_now = (agora + timedelta(hours=1)).isoformat(timespec='seconds')
    with db.conn:
        db.conn.execute(
            "UPDATE agendamento_coleta SET janela_inicio = ?, janela_fim = ? WHERE solicitacao_id = ?",
            (ini_now, fim_now, sol_id),
        )

    # Empresa NAO pode consultar o QR do cidadao -> 403
    proibido = client.get(f'/api/v1/solicitacoes/{sol_id}/comprovante-entrega', headers=h_emp)
    assert proibido.status_code == 403

    # Cidadao gera/consulta QR Code + codigo curto
    comp_resp = client.get(f'/api/v1/solicitacoes/{sol_id}/comprovante-entrega', headers=h_cid)
    assert comp_resp.status_code == 200, comp_resp.get_json()
    comp = comp_resp.get_json()
    assert comp['token_qr'].startswith('ECOTECH:')
    assert comp['codigo_contingencia'].startswith('ECO-')

    atalho = client.post(
        f'/api/v1/operacoes/{sol_id}/avancar', headers=h_emp, json={'peso_kg': '0.3'},
    )
    assert atalho.status_code == 409

    # Confirmacao sem foto -> 400
    sem_foto = client.post(
        f'/api/v1/operacoes/{sol_id}/confirmar-entrega',
        headers=h_emp,
        json={'codigo': comp['codigo_contingencia'], 'peso_kg': '0.3'},
    )
    assert sem_foto.status_code == 400
    assert 'foto' in sem_foto.get_json()['erro'].lower()

    rejeitada = client.post(
        f'/api/v1/operacoes/{sol_id}/confirmar-entrega', headers=h_emp,
        data={'codigo': comp['token_qr'], 'peso_kg': '0.6',
              'foto': (io.BytesIO(PNG_MINIMO), 'entrega.png')},
    )
    assert rejeitada.status_code == 400
    detalhe = client.get(f'/api/v1/solicitacoes/{sol_id}', headers=h_cid).get_json()
    assert not detalhe['fotos']

    # Confirmacao com codigo + foto + peso -> 200 e estado Coletado + confirmado_cidadao
    ok = client.post(
        f'/api/v1/operacoes/{sol_id}/confirmar-entrega',
        headers=h_emp,
        data={
            'codigo': comp['codigo_contingencia'],
            'peso_kg': '0.31',
            'foto': (io.BytesIO(PNG_MINIMO), 'entrega.png'),
        },
        content_type='multipart/form-data',
    )
    assert ok.status_code == 200, ok.get_json()
    body = ok.get_json()
    assert body['estado'] == 'Coletado'
    assert body['confirmado_cidadao'] is True
    assert body['confirmado_empresa'] is True

    detalhes = client.get(f'/api/v1/solicitacoes/{sol_id}', headers=h_cid).get_json()
    assert detalhes['estado'] == 'Coletado'
    assert detalhes['confirmado_cidadao'] is True
    assert detalhes['foto_entrega_url'] is not None
