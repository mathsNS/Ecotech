"""Validação de tamanho antes de carga total e sanitização de metadados EXIF/texto em uploads."""

import struct
from io import BytesIO

from PIL import Image, ImageOps
from werkzeug.utils import secure_filename

MAX_FOTO_BYTES = 5 * 1024 * 1024  # 5 MB por imagem
MAX_FOTOS_POR_SOLICITACAO = 5
MAX_PIXELS = 20_000_000
FORMATOS = {'image/jpeg': 'JPEG', 'image/png': 'PNG', 'image/webp': 'WEBP'}


def remover_exif_jpeg(conteudo: bytes) -> bytes:
    """Remove segmentos APP1..APP15 (EXIF/XMP/IPTC) e COM de um JPEG preservando a imagem."""
    if not conteudo.startswith(b'\xff\xd8'):
        return conteudo
    saida = bytearray(b'\xff\xd8')
    i = 2
    n = len(conteudo)
    while i < n:
        if conteudo[i] != 0xFF:
            saida.extend(conteudo[i:])
            break
        while i < n and conteudo[i] == 0xFF:
            i += 1
        if i >= n:
            break
        marcador = conteudo[i]
        i += 1
        # EOI ou RSTn ou marcadores sem payload
        if marcador == 0xD9:
            saida.extend(b'\xff\xd9')
            break
        if marcador == 0xDA:  # SOS -> resto do arquivo ate EOI eh dado de imagem
            saida.extend(b'\xff\xda')
            saida.extend(conteudo[i:])
            break
        if 0xD0 <= marcador <= 0xD7 or marcador == 0x01:
            saida.extend(bytes([0xFF, marcador]))
            continue
        if i + 2 > n:
            saida.extend(bytes([0xFF, marcador]))
            saida.extend(conteudo[i:])
            break
        tamanho = struct.unpack('>H', conteudo[i:i + 2])[0]
        if tamanho < 2 or i + tamanho > n:
            saida.extend(bytes([0xFF, marcador]))
            saida.extend(conteudo[i:])
            break
        # Descarta APP1..APP15 (0xE1..0xEF, inclui EXIF/XMP) e COM (0xFE)
        if (0xE1 <= marcador <= 0xEF) or marcador == 0xFE:
            i += tamanho
            continue
        saida.extend(bytes([0xFF, marcador]))
        saida.extend(conteudo[i:i + tamanho])
        i += tamanho
    return bytes(saida)


def remover_metadados_png(conteudo: bytes) -> bytes:
    """Remove chunks de metadados (eXIf, tEXt, zTXt, iTXt) de um PNG."""
    assinatura = b'\x89PNG\r\n\x1a\n'
    if not conteudo.startswith(assinatura):
        return conteudo
    descartar = {b'eXIf', b'tEXt', b'zTXt', b'iTXt'}
    saida = bytearray(assinatura)
    i = 8
    n = len(conteudo)
    while i + 12 <= n:
        tamanho = struct.unpack('>I', conteudo[i:i + 4])[0]
        tipo = conteudo[i + 4:i + 8]
        fim = i + 12 + tamanho
        if fim > n:
            saida.extend(conteudo[i:])
            break
        if tipo not in descartar:
            saida.extend(conteudo[i:fim])
        i = fim
        if tipo == b'IEND':
            break
    return bytes(saida)


def sanitizar_metadados_imagem(conteudo: bytes, mime_type: str) -> bytes:
    """Decodifica uma foto estática e grava apenas os pixels na orientação correta."""
    formato = FORMATOS[mime_type]
    try:
        with Image.open(BytesIO(conteudo), formats=[formato]) as imagem:
            if imagem.width * imagem.height > MAX_PIXELS or getattr(imagem, 'is_animated', False):
                raise ValueError('Envie uma foto estática de até 20 megapixels.')
            ImageOps.exif_transpose(imagem, in_place=True)
            modo = 'RGBA' if ('A' in imagem.getbands() or 'transparency' in imagem.info) and formato != 'JPEG' else 'RGB'
            pixels = imagem.convert(modo)
            pixels.info.clear()
            saida = BytesIO()
            pixels.save(saida, format=formato, quality=92)
            return saida.getvalue()
    except (Image.DecompressionBombError, OSError, SyntaxError, struct.error, OverflowError) as exc:
        raise ValueError('Não foi possível ler a imagem enviada.') from exc


def detectar_mime_imagem(cabecalho: bytes) -> str | None:
    if cabecalho.startswith(b'\xff\xd8\xff'):
        return 'image/jpeg'
    if cabecalho.startswith(b'\x89PNG\r\n\x1a\n'):
        return 'image/png'
    if len(cabecalho) > 12 and cabecalho[:4] == b'RIFF' and cabecalho[8:12] == b'WEBP':
        return 'image/webp'
    return None


def ler_foto_validada(
    arquivo, limite_bytes: int = MAX_FOTO_BYTES
) -> tuple[str, str, bytes]:
    """Lê no máximo limite_bytes+1 para evitar OOM, valida magic bytes e remove EXIF."""
    stream = getattr(arquivo, 'stream', arquivo)
    conteudo = stream.read(limite_bytes + 1)
    if len(conteudo) > limite_bytes:
        limite_mb = max(1, limite_bytes // (1024 * 1024))
        raise ValueError(f'Cada foto pode ter no maximo {limite_mb} MB')
    mime_type = detectar_mime_imagem(conteudo)
    if not mime_type:
        raise ValueError('Envie somente fotos JPG, PNG ou WebP')
    declarado = getattr(arquivo, 'mimetype', None)
    if declarado not in (None, '', 'application/octet-stream', mime_type):
        raise ValueError('O tipo informado não corresponde à imagem enviada.')
    limpo = sanitizar_metadados_imagem(conteudo, mime_type)
    if len(limpo) > limite_bytes:
        raise ValueError('A foto processada excede o tamanho máximo.')
    base = secure_filename(str(getattr(arquivo, 'filename', '') or '')).rsplit('.', 1)[0]
    extensao = 'jpg' if mime_type == 'image/jpeg' else FORMATOS[mime_type].lower()
    return f'{base[:170] or "foto"}.{extensao}', mime_type, limpo
