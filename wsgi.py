"""Ponto de entrada WSGI de produção para Gunicorn, Alwaysdata uWSGI e comandos CLI Flask."""

from pathlib import Path

from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent / '.env', override=False)

from ecotech.infrastructure.web import criar_app  # noqa: E402

app = criar_app()
application = app
