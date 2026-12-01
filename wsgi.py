"""Ponto de entrada WSGI de produção para Gunicorn e comandos CLI Flask."""

from ecotech.infrastructure.web import criar_app

app = criar_app()
