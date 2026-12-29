"""Canais externos configuráveis: e-mail transacional (Resend API / SMTP), WhatsApp Cloud API e Push FCM."""

from email.message import EmailMessage
from html import escape
import json
import logging
import os
import re
import smtplib
import urllib.request

logger = logging.getLogger(__name__)


def renderizar_html_email(
    titulo: str,
    paragrafos: list[str],
    *,
    codigo_destaque: str | None = None,
    rodape: str = 'EcoTech · Logística Reversa de Eletrônicos',
) -> str:
    """Gera HTML responsivo limpo na identidade visual oficial da EcoTech."""
    blocos = ''.join(
        f"<p style='margin:0 0 12px;color:#18231B;font-size:15px;line-height:1.6;'>{escape(p)}</p>"
        for p in paragrafos
    )
    bloco_codigo = ''
    if codigo_destaque:
        bloco_codigo = (
            "<div style='margin:18px 0;padding:16px;background:#E6F0E9;border:1px solid #C8DEC9;"
            "border-radius:14px;text-align:center;'>"
            f"<span style='font-family:monospace;font-size:28px;font-weight:800;"
            f"letter-spacing:6px;color:#154B2D;'>{escape(codigo_destaque)}</span>"
            "</div>"
        )
    return (
        "<!doctype html><html lang='pt-BR'><body style='margin:0;padding:24px 12px;"
        "background:#F5F7F5;font-family:Plus Jakarta Sans,Arial,sans-serif;'>"
        "<div style='max-width:560px;margin:0 auto;background:#FFFFFF;border:1px solid #E3E8E4;"
        "border-radius:20px;overflow:hidden;'>"
        "<div style='background:#1E6A43;padding:20px 24px;'>"
        "<p style='margin:0;color:#ECD37B;font-size:11px;font-weight:700;letter-spacing:1px;'>ECOTECH</p>"
        f"<h1 style='margin:6px 0 0;color:#FFFFFF;font-size:20px;font-weight:800;'>{escape(titulo)}</h1>"
        "</div>"
        f"<div style='padding:24px;'>{blocos}{bloco_codigo}</div>"
        "<div style='padding:14px 24px;background:#F5F7F5;border-top:1px solid #E3E8E4;'>"
        f"<p style='margin:0;color:#656E68;font-size:12px;'>{escape(rodape)}</p>"
        "</div></div></body></html>"
    )


class ServicoEmailTransacional:
    """Envia e-mails via Resend HTTPS API (prioritário) ou SMTP (Brevo/SES/outros)."""

    RESEND_URL = 'https://api.resend.com/emails'

    def __init__(self, smtp_factory=smtplib.SMTP, http_sender=None):
        self._smtp_factory = smtp_factory
        self._http_sender = http_sender

    @property
    def provedor(self) -> str:
        if os.environ.get('ECOTECH_RESEND_API_KEY', '').strip():
            return 'resend'
        if os.environ.get('ECOTECH_SMTP_HOST', '').strip():
            return 'smtp'
        return 'desabilitado'

    @property
    def configurado(self) -> bool:
        return self.provedor != 'desabilitado'

    def _enviar_resend(
        self, destinatario: str, assunto: str, corpo: str, corpo_html: str | None = None
    ) -> bool:
        api_key = os.environ.get('ECOTECH_RESEND_API_KEY', '').strip()
        remetente = (
            os.environ.get('ECOTECH_EMAIL_FROM', '').strip()
            or os.environ.get('ECOTECH_SMTP_FROM', '').strip()
            or 'EcoTech <onboarding@resend.dev>'
        )
        payload = {
            'from': remetente,
            'to': [destinatario],
            'subject': assunto,
            'text': corpo,
        }
        if corpo_html:
            payload['html'] = corpo_html
        try:
            if self._http_sender is not None:
                return bool(self._http_sender(self.RESEND_URL, api_key, payload))
            req = urllib.request.Request(
                self.RESEND_URL,
                data=json.dumps(payload).encode('utf-8'),
                headers={
                    'Content-Type': 'application/json',
                    'Authorization': f'Bearer {api_key}',
                    'User-Agent': 'EcoTech/1.0',
                },
                method='POST',
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                return 200 <= resp.status < 300
        except Exception as exc:  # pragma: no cover - fallback defensivo
            logger.warning('Falha ao enviar e-mail Resend para %s: %s', destinatario, exc)
            return False

    def enviar(
        self,
        destinatario: str,
        assunto: str,
        corpo: str,
        *,
        corpo_html: str | None = None,
    ) -> bool:
        destino = str(destinatario or '').strip()
        if not destino or '@' not in destino or destino.endswith('@ecotech.invalid'):
            return False
        if not self.configurado:
            logger.info(
                'Canal de e-mail desabilitado; e-mail ignorado para %s (%s)',
                destino,
                assunto,
            )
            return False

        if self.provedor == 'resend':
            return self._enviar_resend(destino, assunto, corpo, corpo_html=corpo_html)

        host = os.environ.get('ECOTECH_SMTP_HOST', '').strip()
        try:
            porta = int(os.environ.get('ECOTECH_SMTP_PORT', '587'))
        except ValueError:
            porta = 587
        usuario = os.environ.get('ECOTECH_SMTP_USER', '').strip()
        senha = os.environ.get('ECOTECH_SMTP_PASSWORD', '')
        remetente = (
            os.environ.get('ECOTECH_SMTP_FROM', '').strip()
            or os.environ.get('ECOTECH_EMAIL_FROM', '').strip()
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


class ServicoWhatsAppCloud:
    """Adaptador oficial da Meta WhatsApp Cloud API (suporta Sandbox gratuito e producao)."""

    def __init__(self, http_sender=None):
        self._http_sender = http_sender

    @property
    def configurado(self) -> bool:
        return bool(
            os.environ.get('ECOTECH_WHATSAPP_TOKEN', '').strip()
            and os.environ.get('ECOTECH_WHATSAPP_PHONE_ID', '').strip()
        )

    @staticmethod
    def normalizar_telefone_br(telefone: str | None) -> str:
        digitos = re.sub(r'\D', '', str(telefone or ''))
        if not digitos:
            return ''
        if len(digitos) in (10, 11):
            return f'55{digitos}'
        if len(digitos) in (12, 13) and digitos.startswith('55'):
            return digitos
        return digitos if len(digitos) >= 10 else ''

    def _endpoint(self) -> str:
        versao = os.environ.get('ECOTECH_WHATSAPP_API_VERSION', 'v21.0').strip() or 'v21.0'
        phone_id = os.environ.get('ECOTECH_WHATSAPP_PHONE_ID', '').strip()
        return f'https://graph.facebook.com/{versao}/{phone_id}/messages'

    def _post(self, payload: dict) -> bool:
        if not self.configurado:
            return False
        token = os.environ.get('ECOTECH_WHATSAPP_TOKEN', '').strip()
        endpoint = self._endpoint()
        try:
            if self._http_sender is not None:
                return bool(self._http_sender(endpoint, token, payload))
            req = urllib.request.Request(
                endpoint,
                data=json.dumps(payload).encode('utf-8'),
                headers={
                    'Content-Type': 'application/json',
                    'Authorization': f'Bearer {token}',
                },
                method='POST',
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                return 200 <= resp.status < 300
        except Exception as exc:  # pragma: no cover - fallback defensivo
            logger.warning('Falha ao enviar mensagem WhatsApp Cloud: %s', exc)
            return False

    def enviar_texto(self, telefone: str, mensagem: str) -> bool:
        destino = self.normalizar_telefone_br(telefone)
        if not destino or not mensagem or not self.configurado:
            return False
        return self._post({
            'messaging_product': 'whatsapp',
            'recipient_type': 'individual',
            'to': destino,
            'type': 'text',
            'text': {'preview_url': False, 'body': mensagem},
        })

    def enviar_template(
        self,
        telefone: str,
        nome_template: str,
        parametros: list[str] | None = None,
        idioma: str = 'pt_BR',
    ) -> bool:
        destino = self.normalizar_telefone_br(telefone)
        if not destino or not nome_template or not self.configurado:
            return False
        componentes = []
        if parametros:
            componentes.append({
                'type': 'body',
                'parameters': [{'type': 'text', 'text': str(p)} for p in parametros],
            })
        payload = {
            'messaging_product': 'whatsapp',
            'to': destino,
            'type': 'template',
            'template': {
                'name': nome_template,
                'language': {'code': idioma},
                **({'components': componentes} if componentes else {}),
            },
        }
        return self._post(payload)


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
    """Facade de eventos transacionais de domínio (e-mail + WhatsApp + push)."""

    def __init__(
        self,
        email_service: ServicoEmailTransacional | None = None,
        push_service: ServicoPushFCM | None = None,
        whatsapp_service: ServicoWhatsAppCloud | None = None,
    ):
        self.email = email_service or ServicoEmailTransacional()
        self.push = push_service or ServicoPushFCM()
        self.whatsapp = whatsapp_service or ServicoWhatsAppCloud()

    def status_canais(self) -> dict[str, str | bool]:
        return {
            'email': self.email.provedor,
            'whatsapp': self.whatsapp.configurado,
            'push': self.push.configurado,
        }

    def notificar_recuperacao_senha(self, email_destino: str, token: str) -> bool:
        texto = (
            'Recebemos uma solicitação para redefinir sua senha no EcoTech.\n\n'
            f'Use o código de verificação (6 dígitos, válido por 15 minutos): {token}\n\n'
            'Se você não solicitou esta alteração, ignore este e-mail.'
        )
        html = renderizar_html_email(
            'Recuperação de senha',
            [
                'Recebemos uma solicitação para redefinir a senha da sua conta EcoTech.',
                'Digite o código abaixo no aplicativo (válido por 15 minutos):',
                'Se você não solicitou esta alteração, pode ignorar esta mensagem com segurança.',
            ],
            codigo_destaque=token,
        )
        return self.email.enviar(
            email_destino,
            'EcoTech — Recuperação de senha',
            texto,
            corpo_html=html,
        )

    def notificar_saque_pago(
        self,
        email_destino: str,
        valor: float,
        protocolo: str,
        *,
        telefone: str | None = None,
    ) -> bool:
        texto = (
            f'Seu saque via Pix no valor de R$ {valor:.2f} foi pago.\n'
            f'Comprovante/Protocolo: {protocolo}\n\n'
            'Obrigado por reciclar com a EcoTech!'
        )
        html = renderizar_html_email(
            'Saque Pix confirmado',
            [
                f'Seu saque via Pix no valor de R$ {valor:.2f} foi concluído com sucesso.',
                'Guarde o protocolo abaixo para referência:',
                'Obrigado por impulsionar a logística reversa com a EcoTech!',
            ],
            codigo_destaque=protocolo or 'CONFIRMADO',
        )
        ok_email = self.email.enviar(
            email_destino,
            'EcoTech — Saque Pix confirmado',
            texto,
            corpo_html=html,
        )
        if telefone and self.whatsapp.configurado:
            self.whatsapp.enviar_texto(
                telefone,
                f'EcoTech: Seu saque Pix de R$ {valor:.2f} foi pago! Protocolo: {protocolo}.',
            )
        return ok_email

    def notificar_disputa_peso(
        self,
        email_destino: str,
        solicitacao_id: str,
        motivo: str,
        *,
        telefone: str | None = None,
    ) -> bool:
        motivo_txt = motivo or 'Divergência contestada pelo cidadão'
        texto = (
            f'Uma disputa de pesagem foi aberta para a operação #{solicitacao_id[:8]}.\n'
            f'Motivo informado: {motivo_txt}\n\n'
            'A finalização permanece pausada até revisão administrativa.'
        )
        html = renderizar_html_email(
            f'Disputa de peso aberta (#{solicitacao_id[:8]})',
            [
                f'Uma disputa de pesagem foi aberta na operação #{solicitacao_id[:8]}.',
                f'Motivo informado: {motivo_txt}',
                'A finalização permanece pausada até análise administrativa na plataforma.',
            ],
        )
        ok_email = self.email.enviar(
            email_destino,
            f'EcoTech — Disputa de peso aberta (#{solicitacao_id[:8]})',
            texto,
            corpo_html=html,
        )
        if telefone and self.whatsapp.configurado:
            self.whatsapp.enviar_texto(
                telefone,
                f'EcoTech: Disputa de peso aberta na coleta #{solicitacao_id[:8]}. Motivo: {motivo_txt}.',
            )
        return ok_email

    def notificar_coleta_confirmada(
        self,
        email_destino: str,
        solicitacao_id: str,
        peso_kg: float,
        *,
        telefone: str | None = None,
    ) -> bool:
        texto = (
            f'Sua entrega #{solicitacao_id[:8]} foi confirmada com {peso_kg:.2f} kg aferidos.\n'
            'Acompanhe o processamento pelo aplicativo EcoTech.'
        )
        html = renderizar_html_email(
            f'Coleta confirmada (#{solicitacao_id[:8]})',
            [
                f'Sua entrega #{solicitacao_id[:8]} foi recebida e confirmada com {peso_kg:.2f} kg aferidos.',
                'Acompanhe o tratamento e a liberação dos seus incentivos diretamente pelo aplicativo EcoTech.',
            ],
        )
        ok_email = self.email.enviar(
            email_destino,
            f'EcoTech — Coleta confirmada (#{solicitacao_id[:8]})',
            texto,
            corpo_html=html,
        )
        if telefone and self.whatsapp.configurado:
            self.whatsapp.enviar_texto(
                telefone,
                f'EcoTech: Sua coleta #{solicitacao_id[:8]} foi confirmada ({peso_kg:.2f} kg). Acompanhe no app!',
            )
        return ok_email
