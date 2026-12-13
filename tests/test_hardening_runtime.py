"""Testes de hardening de runtime, uploads sem EXIF, ECOTECH_SEED_DEMO e CLI seed-demo."""

import io
import sqlite3
import struct
from werkzeug.datastructures import FileStorage

import pytest
from PIL import Image

from ecotech.infrastructure.uploads import (
    ler_foto_validada,
    remover_exif_jpeg,
    remover_metadados_png,
)
from ecotech.infrastructure.web import criar_app


def _jpeg_com_exif() -> bytes:
    exif_payload = b'Exif\x00\x00GPS_LAT_CONFIDENCIAL_12345'
    app1 = b'\xff\xe1' + struct.pack('>H', len(exif_payload) + 2) + exif_payload
    sos = b'\xff\xda\x00\x08\x01\x01\x00\x00\x3f\x00\x11\x22\x33\xff\xd9'
    return b'\xff\xd8' + app1 + sos


def _png_com_texto() -> bytes:
    def _chunk(tipo: bytes, dados: bytes) -> bytes:
        return struct.pack('>I', len(dados)) + tipo + dados + b'\x00\x00\x00\x00'

    return (
        b'\x89PNG\r\n\x1a\n'
        + _chunk(b'IHDR', b'\x00' * 13)
        + _chunk(b'tEXt', b'Author\x00SEGREDO_GPS')
        + _chunk(b'IDAT', b'\x78\x9c\x03\x00\x00\x00\x00\x01')
        + _chunk(b'IEND', b'')
    )


def test_uploads_remove_exif_jpeg_e_metadados_png_e_limita_tamanho():
    jpg_bruto = _jpeg_com_exif()
    assert b'GPS_LAT_CONFIDENCIAL' in jpg_bruto
    jpg_limpo = remover_exif_jpeg(jpg_bruto)
    assert jpg_limpo.startswith(b'\xff\xd8')
    assert jpg_limpo.endswith(b'\xff\xd9')
    assert b'GPS_LAT_CONFIDENCIAL' not in jpg_limpo

    png_bruto = _png_com_texto()
    assert b'SEGREDO_GPS' in png_bruto
    png_limpo = remover_metadados_png(png_bruto)
    assert png_limpo.startswith(b'\x89PNG\r\n\x1a\n')
    assert b'SEGREDO_GPS' not in png_limpo

    # Stream maior que o limite deve ser rejeitado sem carregar tudo
    grande = FileStorage(
        stream=io.BytesIO(b'\xff\xd8\xff' + b'A' * 2048),
        filename='grande.jpg',
    )
    with pytest.raises(ValueError, match='no maximo'):
        ler_foto_validada(grande, limite_bytes=1024)

    with pytest.raises(ValueError):
        ler_foto_validada(FileStorage(stream=io.BytesIO(jpg_bruto), filename='incompleta.jpg'))


@pytest.mark.parametrize('formato,ext', [('JPEG', 'jpg'), ('PNG', 'png'), ('WEBP', 'webp')])
def test_foto_valida_preserva_orientacao_sem_metadados(formato, ext):
    buf = io.BytesIO()
    imagem = Image.new('RGB', (7, 3))
    exif = Image.Exif()
    exif[270] = 'LOCALIZACAO_PRIVADA'
    exif[274] = 6
    imagem.save(buf, format=formato, exif=exif)
    bruto = buf.getvalue()
    assert b'LOCALIZACAO_PRIVADA' in bruto
    mime = f'image/{formato.lower()}'
    nome, tipo, limpo = ler_foto_validada(FileStorage(
        stream=io.BytesIO(bruto), filename='../foto."txt', content_type=mime,
    ))
    assert tipo == mime
    assert nome == f'foto.{ext}'
    assert b'LOCALIZACAO_PRIVADA' not in limpo
    with Image.open(io.BytesIO(limpo)) as limpa:
        assert limpa.size == (3, 7)
        assert not limpa.getexif()
    with pytest.raises(ValueError, match='tipo'):
        ler_foto_validada(FileStorage(stream=io.BytesIO(bruto), content_type='text/plain'))


def test_producao_desativa_seed_por_padrao_expoe_health_e_cli_seed_demo(
    tmp_path, monkeypatch
):
    db_path = str(tmp_path / 'prod_hardening.db')
    orig_connect = sqlite3.connect
    import ecotech.infrastructure.persistence.dados as dados_mod

    monkeypatch.setattr(
        dados_mod.sqlite3,
        'connect',
        lambda path, **kwargs: orig_connect(db_path, **kwargs),
    )
    monkeypatch.delenv('WERKZEUG_RUN_MAIN', raising=False)
    monkeypatch.delenv('ECOTECH_SEED_DEMO', raising=False)
    monkeypatch.setenv('ECOTECH_ENV', 'production')
    monkeypatch.setenv('ECOTECH_SECRET_KEY', 's' * 40)
    monkeypatch.setenv('ECOTECH_JWT_SECRET', 'j' * 40)
    monkeypatch.setenv('ECOTECH_MAX_UPLOAD_MB', '12')

    app = criar_app()
    assert app.config['MAX_CONTENT_LENGTH'] == 12 * 1024 * 1024
    assert app.config['SEED_DEMO_ENABLED'] is False

    db = dados_mod.Dados()
    assert db.contar_usuarios() == 0

    client = app.test_client()
    health = client.get('/health')
    assert health.status_code == 200
    assert health.get_json()['status'] == 'ok'
    assert health.get_json()['env'] == 'production'

    # CLI seed-demo popula sob demanda
    runner = app.test_cli_runner()
    res = runner.invoke(args=['seed-demo'])
    assert res.exit_code == 0, res.output
    assert db.contar_usuarios() > 0
