"""Canais externos configuráveis: e-mail transacional via SMTP e gancho Push (FCM)."""

from email.message import EmailMessage
import json
import logging
import os
import smtplib
import urllib.request

logger = logging.getLogger(__name__)


class ServicoEmailTransacional:
    """Envia e-mails transacionais quando ECOTECH_SMTP_HOST estiver configurado."""

    def __init__(self, smtp_factory=smtplib.SMTP):
        self._smtp_factory = smtp_factory

    @property
    def configurado(self) -> bool:
        return bool(os.environ.get('ECOTECH_SMTP_HOST', '').strip())

    def enviar(self, destinatario: str, assunto: str, corpo: str) -> bool:
        destino = str(destinatario or '').strip()
        if not destino or '@' not in destino or destino.endswith('@ecotech.invalid'):
            return False
        if not self.configurado:
            logger.info(
                'SMTP desabilitado; e-mail transacional ignorado para %s (%s)',
                destino,
                assunto,
            )
            return False

        host = os.environ.get('ECOTECH_SMTP_HOST', '').strip()
        try:
            porta = int(os.environ.get('ECOTECH_SMTP_PORT', '587'))
        except ValueError:
            porta = 587
        usuario = os.environ.get('ECOTECH_SMTP_USER', '').strip()
        senha = os.environ.get('ECOTECH_SMTP_PASSWORD', '')
        remetente = (
            os.environ.get('ECOTECH_SMTP_FROM', '').strip()
            or usuario
            or 'no-reply@ecotech.local'
        )
        usar_tls = os.environ.get('ECOTECH_SMTP_TLS', 'true').strip().lower() not in (
            '0', 'false', 'no', 'nao',
        )

        msg = EmailMessage()
        msg['Subject'] = assunto
        msg['From'] = remetente
        msg['To'] = destino
        msg.set_content(corpo)

        try:
            with self._smtp_factory(host, porta, timeout=10) as servidor:
                if usar_tls and hasattr(servidor, 'starttls'):
                    servidor.starttls()
                if usuario:
                    servidor.login(usuario, senha)
                servidor.send_message(msg)
            return True
        except Exception as exc:  # pragma: no cover - fallback defensivo
            logger.warning('Falha ao enviar e-mail SMTP para %s: %s', destino, exc)
            return False


class ServicoPushFCM:
    """Gancho estruturado de notificações push (FCM HTTP v1 / legado via env)."""

    def __init__(self, http_sender=None):
        self._http_sender = http_sender

    @property
    def configurado(self) -> bool:
        return bool(
            os.environ.get('ECOTECH_FCM_ENDPOINT', '').strip()
            and os.environ.get('ECOTECH_FCM_SERVER_KEY', '').strip()
        )

    @staticmethod
    def montar_payload(
        token_dispositivo: str,
        titulo: str,
        mensagem: str,
        dados_extra: dict | None = None,
    ) -> dict:
        return {
            'to': token_dispositivo,
            'notification': {'title': titulo, 'body': mensagem},
            'data': {
                str(k): str(v) for k, v in (dados_extra or {}).items()
            },
        }

    def enviar_push(
        self,
        token_dispositivo: str,
        titulo: str,
        mensagem: str,
        dados_extra: dict | None = None,
    ) -> bool:
        if not token_dispositivo or not self.configurado:
            return False
        endpoint = os.environ.get('ECOTECH_FCM_ENDPOINT', '').strip()
        chave = os.environ.get('ECOTECH_FCM_SERVER_KEY', '').strip()
        payload = self.montar_payload(token_dispositivo, titulo, mensagem, dados_extra)
        try:
            if self._http_sender is not None:
                return bool(self._http_sender(endpoint, chave, payload))
            req = urllib.request.Request(
                endpoint,
                data=json.dumps(payload).encode('utf-8'),
                headers={
                    'Content-Type': 'application/json',
                    'Authorization': f'Bearer {chave}',
                },
                method='POST',
            )
            with urllib.request.urlopen(req, timeout=8) as resp:
                return 200 <= resp.status < 300
        except Exception as exc:  # pragma: no cover - fallback defensivo
            logger.warning('Falha ao enviar push FCM: %s', exc)
            return False


class DespachanteNotificacoesExternas:
    """Facade de eventos transacionais de domínio (e-mail + push)."""

    def __init__(
        self,
        email_service: ServicoEmailTransacional | None = None,
        push_service: ServicoPushFCM | None = None,
    ):
        self.email = email_service or ServicoEmailTransacional()
        self.push = push_service or ServicoPushFCM()

    def notificar_recuperacao_senha(self, email_destino: str, token: str) -> bool:
        return self.email.enviar(
            email_destino,
            'EcoTech — Recuperação de senha',
            (
                'Recebemos uma solicitação para redefinir sua senha no EcoTech.\n\n'
                f'Use o código de verificação (6 dígitos, válido por 15 minutos): {token}\n\n'
                'Se você não solicitou esta alteração, ignore este e-mail.'
            ),
        )

    def notificar_saque_pago(
        self, email_destino: str, valor: float, protocolo: str
    ) -> bool:
        return self.email.enviar(
            email_destino,
            'EcoTech — Saque Pix confirmado',
            (
                f'Seu saque via Pix no valor de R$ {valor:.2f} foi pago.\n'
                f'Comprovante/Protocolo: {protocolo}\n\n'
                'Obrigado por reciclar com a EcoTech!'
            ),
        )

    def notificar_disputa_peso(
        self, email_destino: str, solicitacao_id: str, motivo: str
    ) -> bool:
        return self.email.enviar(
            email_destino,
            f'EcoTech — Disputa de peso aberta (#{solicitacao_id[:8]})',
            (
                f'Uma disputa de pesagem foi aberta para a operação #{solicitacao_id[:8]}.\n'
                f'Motivo informado: {motivo or "Divergência contestada pelo cidadão"}\n\n'
                'A finalização permanece pausada até revisão administrativa.'
            ),
        )

    def notificar_coleta_confirmada(
        self, email_destino: str, solicitacao_id: str, peso_kg: float
    ) -> bool:
        return self.email.enviar(
            email_destino,
            f'EcoTech — Coleta confirmada (#{solicitacao_id[:8]})',
            (
                f'Sua entrega #{solicitacao_id[:8]} foi confirmada com {peso_kg:.2f} kg aferidos.\n'
                'Acompanhe o processamento pelo aplicativo EcoTech.'
            ),
        )
