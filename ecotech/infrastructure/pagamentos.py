"""Gateway de pagamentos plugavel com implementacao oficial Asaas (Sandbox gratuito e Producao).

Suporta:
- Assinaturas recorrentes B2B (Planos Professional e Enterprise via Pix, Boleto ou Cartao)
- Transferencias Pix automatizadas para saques de cidadaos (payout API)
- Validacao segura de webhooks (comparacao em tempo constante)
"""

from __future__ import annotations

from abc import ABC, abstractmethod
from datetime import date, timedelta
import hmac
import json
import logging
import os
import re
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

logger = logging.getLogger(__name__)


def inferir_tipo_chave_pix_asaas(chave_pix: str, tipo_informado: str = '') -> tuple[str, str]:
    """Normaliza chave Pix e retorna (chave_normalizada, pixAddressKeyType da Asaas)."""
    limpa = str(chave_pix or '').strip()
    tipo = str(tipo_informado or '').strip().lower()
    if not limpa:
        raise ValueError('Chave Pix obrigatoria para transferencia.')

    if tipo == 'email' or '@' in limpa:
        return limpa.lower(), 'EMAIL'

    digitos = re.sub(r'\D', '', limpa)
    if tipo == 'cpf' or (not tipo and len(digitos) == 11 and not limpa.startswith('+')):
        if len(digitos) == 11:
            return digitos, 'CPF'
    if tipo == 'cnpj' or (not tipo and len(digitos) == 14):
        if len(digitos) == 14:
            return digitos, 'CNPJ'
    if tipo in ('telefone', 'phone') or limpa.startswith('+'):
        if len(digitos) in (10, 11):
            return f'+55{digitos}', 'PHONE'
        if len(digitos) in (12, 13) and digitos.startswith('55'):
            return f'+{digitos}', 'PHONE'
        raise ValueError('Telefone Pix invalido.')
    return limpa, 'EVP'


class GatewayPagamento(ABC):
    """Interface agnostica de PSP (permite trocar Asaas por Efi/Mercado Pago sem tocar no dominio)."""

    provedor: str = 'desabilitado'

    @property
    @abstractmethod
    def configurado(self) -> bool:
        """Indica se o gateway possui credenciais ativas."""

    @property
    def ambiente(self) -> str:
        return 'desabilitado'

    @abstractmethod
    def validar_webhook(self, token_recebido: str) -> bool:
        """Valida autenticidade do webhook recebido."""

    @abstractmethod
    def garantir_cliente(
        self, *, empresa_id: str, nome: str, email: str, cnpj: str, customer_id_existente: str | None = None
    ) -> str:
        """Retorna o ID do cliente no PSP, criando caso necessario."""

    @abstractmethod
    def criar_assinatura_plano(
        self,
        *,
        customer_id: str,
        plano_id: str,
        nome_plano: str,
        valor_mensal: float,
        external_reference: str,
        billing_type: str = 'PIX',
    ) -> dict:
        """Cria assinatura mensal e retorna dados de checkout/Pix."""

    @abstractmethod
    def cancelar_assinatura(self, subscription_id: str) -> bool:
        """Cancela assinatura recorrente no PSP."""

    @abstractmethod
    def transferir_pix(
        self,
        *,
        valor_reais: float,
        chave_pix: str,
        tipo_chave_pix: str = '',
        descricao: str = '',
        external_reference: str = '',
    ) -> dict:
        """Inicia transferencia Pix de saque e retorna dados do PSP."""


class AsaasGateway(GatewayPagamento):
    """Implementacao oficial REST v3 da Asaas (suporta Sandbox gratuito e Producao)."""

    provedor = 'asaas'
    BASE_URLS = {
        'sandbox': 'https://api-sandbox.asaas.com/v3',
        'production': 'https://api.asaas.com/v3',
    }

    def __init__(
        self,
        *,
        api_key: str | None = None,
        ambiente: str | None = None,
        webhook_token: str | None = None,
        http_client=None,
        timeout: int = 15,
    ) -> None:
        self._api_key = (api_key if api_key is not None else os.environ.get('ECOTECH_ASAAS_API_KEY', '')).strip()
        env_raw = (ambiente if ambiente is not None else os.environ.get('ECOTECH_ASAAS_ENV', 'sandbox')).strip().lower()
        self._ambiente = 'production' if env_raw in ('production', 'prod') else 'sandbox'
        self._webhook_token = (
            webhook_token if webhook_token is not None else os.environ.get('ECOTECH_ASAAS_WEBHOOK_TOKEN', '')
        ).strip()
        self._http_client = http_client
        self._timeout = timeout

    @property
    def configurado(self) -> bool:
        return bool(self._api_key)

    @property
    def ambiente(self) -> str:
        return self._ambiente if self.configurado else 'desabilitado'

    @property
    def base_url(self) -> str:
        return self.BASE_URLS[self._ambiente]

    def validar_webhook(self, token_recebido: str) -> bool:
        if not self._webhook_token:
            return False
        return hmac.compare_digest(str(token_recebido or '').strip(), self._webhook_token)

    def _request(self, metodo: str, caminho: str, body: dict | None = None) -> dict:
        if not self.configurado:
            raise RuntimeError('Gateway Asaas nao configurado (defina ECOTECH_ASAAS_API_KEY).')
        url = f"{self.base_url}/{caminho.lstrip('/')}"
        if self._http_client is not None:
            return self._http_client(metodo.upper(), url, self._api_key, body)

        data = json.dumps(body).encode('utf-8') if body is not None else None
        req = Request(
            url,
            data=data,
            headers={
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'access_token': self._api_key,
                'User-Agent': 'EcoTech/1.0',
            },
            method=metodo.upper(),
        )
        try:
            with urlopen(req, timeout=self._timeout) as resp:
                raw = resp.read().decode('utf-8')
                return json.loads(raw) if raw else {}
        except HTTPError as exc:
            detalhe = exc.read().decode('utf-8', errors='ignore') if exc.fp else ''
            logger.warning('Erro Asaas %s %s -> HTTP %s: %s', metodo, caminho, exc.code, detalhe[:240])
            raise ValueError(f'Gateway Asaas rejeitou a operacao (HTTP {exc.code}).') from exc
        except (URLError, TimeoutError, OSError) as exc:
            logger.warning('Falha de comunicacao com Asaas: %s', exc)
            raise RuntimeError('Nao foi possivel comunicar com o gateway de pagamentos agora.') from exc

    def garantir_cliente(
        self, *, empresa_id: str, nome: str, email: str, cnpj: str, customer_id_existente: str | None = None
    ) -> str:
        if customer_id_existente:
            return customer_id_existente
        doc_limpo = re.sub(r'[^0-9A-Za-z]', '', str(cnpj or '')).upper()
        resp = self._request('POST', '/customers', {
            'name': str(nome or 'Empresa EcoTech')[:120],
            'email': str(email or '').strip(),
            'cpfCnpj': doc_limpo,
            'externalReference': f'empresa:{empresa_id}',
            'notificationDisabled': False,
        })
        cid = str(resp.get('id') or '').strip()
        if not cid:
            raise ValueError('Asaas nao retornou identificador de cliente.')
        return cid

    def criar_assinatura_plano(
        self,
        *,
        customer_id: str,
        plano_id: str,
        nome_plano: str,
        valor_mensal: float,
        external_reference: str,
        billing_type: str = 'PIX',
    ) -> dict:
        tipo = str(billing_type or 'PIX').strip().upper()
        if tipo not in ('PIX', 'BOLETO', 'CREDIT_CARD', 'UNDEFINED'):
            tipo = 'PIX'
        vencimento = (date.today() + timedelta(days=1)).isoformat()
        sub = self._request('POST', '/subscriptions', {
            'customer': customer_id,
            'billingType': tipo,
            'value': round(float(valor_mensal), 2),
            'nextDueDate': vencimento,
            'cycle': 'MONTHLY',
            'description': f'EcoTech Plano {nome_plano}',
            'externalReference': external_reference,
        })
        sub_id = str(sub.get('id') or '').strip()
        if not sub_id:
            raise ValueError('Asaas nao retornou identificador de assinatura.')

        payment_id = None
        invoice_url = None
        pix_copia_cola = None
        pix_qr_base64 = None

        try:
            pagamentos = self._request('GET', f'/subscriptions/{sub_id}/payments')
            lista = pagamentos.get('data') or []
            if lista:
                primeiro = lista[0]
                payment_id = str(primeiro.get('id') or '').strip() or None
                invoice_url = primeiro.get('invoiceUrl') or primeiro.get('bankSlipUrl')
                if payment_id and tipo in ('PIX', 'UNDEFINED'):
                    qr = self._request('GET', f'/payments/{payment_id}/pixQrCode')
                    pix_copia_cola = qr.get('payload')
                    pix_qr_base64 = qr.get('encodedImage')
        except Exception as exc:  # pragma: no cover - degradacao segura se cobrança ainda estiver provisionando
            logger.info('Detalhes de cobranca da assinatura %s ainda pendentes: %s', sub_id, exc)

        return {
            'provedor': self.provedor,
            'ambiente': self.ambiente,
            'psp_customer_id': customer_id,
            'psp_subscription_id': sub_id,
            'psp_payment_id': payment_id,
            'invoice_url': invoice_url,
            'pix_copia_cola': pix_copia_cola,
            'pix_qr_base64': pix_qr_base64,
            'status': 'pendente',
        }

    def cancelar_assinatura(self, subscription_id: str) -> bool:
        if not subscription_id:
            return False
        resp = self._request('DELETE', f'/subscriptions/{subscription_id}')
        return bool(resp.get('deleted', True))

    def transferir_pix(
        self,
        *,
        valor_reais: float,
        chave_pix: str,
        tipo_chave_pix: str = '',
        descricao: str = '',
        external_reference: str = '',
    ) -> dict:
        chave_norm, tipo_asaas = inferir_tipo_chave_pix_asaas(chave_pix, tipo_chave_pix)
        payload = {
            'value': round(float(valor_reais), 2),
            'operationType': 'PIX',
            'pixAddressKey': chave_norm,
            'pixAddressKeyType': tipo_asaas,
            'description': (descricao or 'Saque EcoTech')[:100],
        }
        if external_reference:
            payload['externalReference'] = external_reference[:100]
        resp = self._request('POST', '/transfers', payload)
        transfer_id = str(resp.get('id') or '').strip()
        if not transfer_id:
            raise ValueError('Asaas nao retornou identificador de transferencia Pix.')
        status_psp = str(resp.get('status') or 'PENDING').upper()
        return {
            'provedor': self.provedor,
            'ambiente': self.ambiente,
            'transfer_id': transfer_id,
            'status': status_psp,
            'protocolo': str(resp.get('endToEndIdentifier') or transfer_id),
            'comprovante_url': resp.get('transactionReceiptUrl'),
        }


def criar_gateway_pagamento_padrao() -> GatewayPagamento:
    return AsaasGateway()
