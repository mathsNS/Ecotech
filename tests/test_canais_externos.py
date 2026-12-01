"""Testes dos canais externos configuráveis: SMTP transacional e gancho Push FCM."""

from ecotech.infrastructure.notificacoes_externas import (
    DespachanteNotificacoesExternas,
    ServicoEmailTransacional,
    ServicoPushFCM,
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
