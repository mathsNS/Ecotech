"""Testes dos canais externos configuráveis: SMTP transacional e gancho Push FCM."""

from ecotech.infrastructure.notificacoes_externas import (
    DespachanteNotificacoesExternas,
    ServicoEmailTransacional,
    ServicoPushFCM,
    ServicoWhatsAppCloud,
)


class _FakeSMTP:
    def __init__(self, host, port, timeout=10):
        self.host = host
        self.port = port
        self.tls = False
        self.login_args = None
        self.mensagens = []

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def starttls(self):
        self.tls = True

    def login(self, user, password):
        self.login_args = (user, password)

    def send_message(self, msg):
        self.mensagens.append(msg)


def test_smtp_noop_quando_desconfigurado_e_envia_quando_configurado(monkeypatch):
    monkeypatch.delenv('ECOTECH_SMTP_HOST', raising=False)
    serv_off = ServicoEmailTransacional()
    assert serv_off.configurado is False
    assert serv_off.enviar('joao@ecotech.com', 'Teste', 'Corpo') is False

    instancias = []

    def _factory(host, port, timeout=10):
        cli = _FakeSMTP(host, port, timeout)
        instancias.append(cli)
        return cli

    monkeypatch.setenv('ECOTECH_SMTP_HOST', 'smtp.teste.local')
    monkeypatch.setenv('ECOTECH_SMTP_PORT', '587')
    monkeypatch.setenv('ECOTECH_SMTP_USER', 'bot@ecotech.com')
    monkeypatch.setenv('ECOTECH_SMTP_PASSWORD', 'segredo')

    desp = DespachanteNotificacoesExternas(
        email_service=ServicoEmailTransacional(smtp_factory=_factory)
    )
    assert desp.notificar_recuperacao_senha('joao@ecotech.com', 'TOK-1234') is True
    assert desp.notificar_saque_pago('joao@ecotech.com', 50.0, 'PIX-999') is True
    assert desp.notificar_disputa_peso('emp@ecotech.com', 'sol-12345678', 'Divergencia') is True
    assert desp.notificar_coleta_confirmada('joao@ecotech.com', 'sol-12345678', 4.5) is True
    assert len(instancias) == 4
    assert instancias[0].tls is True
    assert instancias[0].login_args == ('bot@ecotech.com', 'segredo')
    assert 'TOK-1234' in instancias[0].mensagens[0].get_content()

    # E-mail anonimizado LGPD nunca dispara envio
    assert desp.notificar_saque_pago('anon_1234@ecotech.invalid', 10.0, 'P') is False


def test_fcm_push_monta_payload_e_dispara_quando_configurado(monkeypatch):
    monkeypatch.delenv('ECOTECH_FCM_ENDPOINT', raising=False)
    monkeypatch.delenv('ECOTECH_FCM_SERVER_KEY', raising=False)
    push_off = ServicoPushFCM()
    assert push_off.enviar_push('dev-tok-1', 'Titulo', 'Corpo') is False

    enviados = []
    monkeypatch.setenv('ECOTECH_FCM_ENDPOINT', 'https://fcm.teste.local/send')
    monkeypatch.setenv('ECOTECH_FCM_SERVER_KEY', 'key-123')
    push_on = ServicoPushFCM(
        http_sender=lambda ep, key, payload: enviados.append((ep, key, payload)) or True
    )
    ok = push_on.enviar_push(
        'dev-tok-1', 'Coleta amanhã', 'Sua coleta está agendada para 10h.', {'sol_id': 's1'}
    )
    assert ok is True
    assert len(enviados) == 1
    assert enviados[0][2]['to'] == 'dev-tok-1'
    assert enviados[0][2]['data']['sol_id'] == 's1'


def test_resend_http_envia_texto_e_html_identidade_ecotech(monkeypatch):
    monkeypatch.delenv('ECOTECH_SMTP_HOST', raising=False)
    monkeypatch.setenv('ECOTECH_RESEND_API_KEY', 're_test_12345')
    monkeypatch.setenv('ECOTECH_EMAIL_FROM', 'EcoTech <no-reply@ecotech.com.br>')

    enviados = []
    email_svc = ServicoEmailTransacional(
        http_sender=lambda url, key, payload: enviados.append((url, key, payload)) or True
    )
    assert email_svc.provedor == 'resend'
    desp = DespachanteNotificacoesExternas(email_service=email_svc)
    assert desp.notificar_recuperacao_senha('ana@ecotech.com.br', '654321') is True

    assert len(enviados) == 1
    url, key, payload = enviados[0]
    assert url == 'https://api.resend.com/emails'
    assert key == 're_test_12345'
    assert payload['to'] == ['ana@ecotech.com.br']
    assert '654321' in payload['text']
    assert '654321' in payload['html']
    assert '#1E6A43' in payload['html']


def test_whatsapp_cloud_api_normaliza_telefone_br_e_envia_texto_e_template(monkeypatch):
    monkeypatch.delenv('ECOTECH_WHATSAPP_TOKEN', raising=False)
    monkeypatch.delenv('ECOTECH_WHATSAPP_PHONE_ID', raising=False)
    wa_off = ServicoWhatsAppCloud()
    assert wa_off.configurado is False
    assert wa_off.enviar_texto('(88) 99999-1234', 'Oi') is False
    assert ServicoWhatsAppCloud.normalizar_telefone_br('(88) 99999-1234') == '5588999991234'
    assert ServicoWhatsAppCloud.normalizar_telefone_br('+55 11 98888-7777') == '5511988887777'

    enviados = []
    monkeypatch.setenv('ECOTECH_WHATSAPP_TOKEN', 'EAAG_TESTE')
    monkeypatch.setenv('ECOTECH_WHATSAPP_PHONE_ID', '1020304050')
    monkeypatch.setenv('ECOTECH_WHATSAPP_API_VERSION', 'v21.0')
    wa_on = ServicoWhatsAppCloud(
        http_sender=lambda ep, tok, payload: enviados.append((ep, tok, payload)) or True
    )
    assert wa_on.enviar_texto('(88) 99999-1234', 'Saque pago!') is True
    assert wa_on.enviar_template('88999991234', 'saque_pago', ['R$ 50,00', 'PIX-99']) is True

    assert len(enviados) == 2
    assert enviados[0][0] == 'https://graph.facebook.com/v21.0/1020304050/messages'
    assert enviados[0][2]['to'] == '5588999991234'
    assert enviados[0][2]['type'] == 'text'
    assert enviados[1][2]['type'] == 'template'
    assert enviados[1][2]['template']['name'] == 'saque_pago'
    assert enviados[1][2]['template']['components'][0]['parameters'][0]['text'] == 'R$ 50,00'

    desp = DespachanteNotificacoesExternas(whatsapp_service=wa_on)
    status = desp.status_canais()
    assert status['whatsapp'] is True


def test_fcm_http_v1_envia_com_oauth2_e_desativa_token_unregistered(tmp_path, monkeypatch):
    import json
    from ecotech.infrastructure.persistence.dados import Dados
    from ecotech.infrastructure.web import criar_app

    creds = {
        'project_id': 'ecotech-app-prod',
        'client_email': 'fcm@ecotech-app-prod.iam.gserviceaccount.com',
        'private_key': '-----BEGIN PRIVATE KEY-----\nFAKE\n-----END PRIVATE KEY-----\n',
    }
    monkeypatch.setenv('ECOTECH_FCM_CREDENTIALS_JSON', json.dumps(creds))
    monkeypatch.setenv('ECOTECH_DB_PATH', str(tmp_path / 'push.db'))
    monkeypatch.setenv('ECOTECH_SEED_DEMO', 'true')
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'segredo-jwt-push-fcm-v1-32-chars!!')

    chamadas = []

    def _fake_sender(endpoint, token, payload):
        chamadas.append((endpoint, token, payload))
        if payload['message']['token'] == 'tok_dispositivo_morto_001':
            return 'UNREGISTERED'
        return True

    push = ServicoPushFCM(
        http_sender=_fake_sender,
        token_provider=lambda info: ('ya29.oauth_access_token_teste', 3600),
    )
    assert push.modo == 'fcm_v1'
    desp = DespachanteNotificacoesExternas(push_service=push)
    assert desp.status_canais()['push'] == 'fcm_v1'

    app = criar_app()
    app.config['TESTING'] = True
    client = app.test_client()
    r_login = client.post(
        '/api/v1/auth/login',
        json={'tipo': 'cidadao', 'credencial': '12345678909', 'senha': 'cidadao123'},
    )
    assert r_login.status_code == 200
    hdr = {'Authorization': f"Bearer {r_login.get_json()['access_token']}"}
    uid = r_login.get_json()['usuario']['id']

    # Registra 2 tokens via API (1 ativo, 1 que respondera UNREGISTERED)
    r1 = client.post(
        '/api/v1/dispositivos/push-token',
        headers=hdr,
        json={'token': 'tok_dispositivo_ativo_001', 'plataforma': 'android'},
    )
    r2 = client.post(
        '/api/v1/dispositivos/push-token',
        headers=hdr,
        json={'token': 'tok_dispositivo_morto_001', 'plataforma': 'android'},
    )
    assert r1.status_code == 201 and r2.status_code == 201

    dados = Dados()
    try:
        enviados = desp.notificar_usuario_push(
            dados, uid, 'Saque pago', 'Seu Pix chegou!', {'saque_id': 'sq1'}
        )
        assert enviados == 1
        assert len(chamadas) == 2
        assert chamadas[0][0] == 'https://fcm.googleapis.com/v1/projects/ecotech-app-prod/messages:send'
        assert chamadas[0][1] == 'ya29.oauth_access_token_teste'
        assert chamadas[0][2]['message']['android']['notification']['color'] == '#1E6A43'

        # Token morto foi desativado automaticamente!
        ativos = [t['token'] for t in dados.listar_push_tokens_ativos(uid)]
        assert ativos == ['tok_dispositivo_ativo_001']
    finally:
        dados.conn.close()

    # DELETE no logout desativa o token restante
    r_del = client.delete(
        '/api/v1/dispositivos/push-token',
        headers=hdr,
        json={'token': 'tok_dispositivo_ativo_001'},
    )
    assert r_del.status_code == 200 and r_del.get_json()['removido'] is True
