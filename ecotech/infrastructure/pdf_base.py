"""Base visual corporativa moderna para documentos PDF da EcoTech.

Padroniza tipografia UTF-8 (Plus Jakarta Sans), paleta institucional, cabeçalho
claro com logo EcoTech, QR Code vetorial de autenticidade (segno), marca d'água
diagonal de rascunho, hash SHA-256 e formatação brasileira (BR).
"""

from __future__ import annotations

import hashlib
from datetime import datetime
from pathlib import Path
from typing import Sequence

import segno
from fpdf import FPDF

_STATIC_DIR = Path(__file__).resolve().parent / "static"
_FONTS_DIR = _STATIC_DIR / "fonts"
_LOGO_PATH = _STATIC_DIR / "images" / "ecotech navbar.png"

# Paleta corporativa moderna EcoTech
COR_VERDE = (30, 106, 67)          # #1E6A43
COR_VERDE_ESCURO = (21, 75, 45)    # #154B2D
COR_VERDE_SUAVE = (232, 243, 237)  # #E8F3ED
COR_TEXTO = (17, 24, 21)           # #111815
COR_TEXTO_MUTED = (82, 96, 89)     # #526059
COR_FUNDO = (246, 248, 247)        # #F6F8F7
COR_BORDA = (220, 228, 224)        # #DCE4E0
COR_AMBAR_TEXTO = (146, 64, 14)    # #92400E
COR_AMBAR_BG = (254, 243, 199)     # #FEF3C7
COR_SUCESSO_TEXTO = (21, 101, 52)  # #156534
COR_SUCESSO_BG = (220, 252, 231)   # #DCFCE7
COR_MARCA_DAGUA = (234, 214, 180)


def fmt_num(valor, casas: int = 2) -> str:
    try:
        n = float(valor or 0)
    except (TypeError, ValueError):
        n = 0.0
    texto = f"{n:,.{casas}f}"
    return texto.replace(",", "_").replace(".", ",").replace("_", ".")


def fmt_moeda(valor) -> str:
    return f"R$ {fmt_num(valor, 2)}"


def fmt_doc(valor: str | None) -> str:
    raw = str(valor or "").strip()
    if not raw:
        return "Não informado"
    limpo = "".join(ch for ch in raw if ch.isalnum()).upper()
    if len(limpo) == 11 and limpo.isdigit():
        return f"{limpo[:3]}.{limpo[3:6]}.{limpo[6:9]}-{limpo[9:]}"
    if len(limpo) == 14:
        return f"{limpo[:2]}.{limpo[2:5]}.{limpo[5:8]}/{limpo[8:12]}-{limpo[12:]}"
    return raw


def fmt_data_br(valor, incluir_hora: bool = False) -> str:
    if isinstance(valor, datetime):
        return valor.strftime("%d/%m/%Y %H:%M" if incluir_hora else "%d/%m/%Y")
    texto = str(valor or "").strip()
    if not texto:
        return "Não informado"
    try:
        dt = datetime.fromisoformat(texto.replace("Z", "+00:00"))
        return dt.strftime("%d/%m/%Y %H:%M" if incluir_hora else "%d/%m/%Y")
    except ValueError:
        pass
    if len(texto) >= 10 and texto[4] == "-" and texto[7] == "-":
        base = f"{texto[8:10]}/{texto[5:7]}/{texto[0:4]}"
        if incluir_hora and len(texto) >= 16:
            return f"{base} {texto[11:16]}"
        return base
    return texto


def classificar_residuo_ibama(categoria_ou_nome: str | None) -> tuple[str, str]:
    """Retorna (codigo_ibama, classe_nbr10004) conforme lista IBAMA / NBR 10004."""
    norm = str(categoria_ou_nome or "").strip().lower()
    if any(k in norm for k in ("bateria", "pilha", "lítio", "litio", "nobreak")):
        return ("16 06 01*", "Classe I - Perigoso")
    if any(
        k in norm
        for k in (
            "celular",
            "smartphone",
            "tablet",
            "notebook",
            "computador",
            "desktop",
            "monitor",
            "tv",
            "televis",
            "placa",
            "servidor",
            "impressora",
            "console",
        )
    ):
        return ("16 02 13*", "Classe I - Perigoso")
    if any(k in norm for k in ("cabo", "carregador", "fonte", "acessor", "acessór", "teclado", "mouse")):
        return ("16 02 16", "Classe II A - Não Inerte")
    return ("16 02 14", "Classe II A - Não Inerte")


def gerar_hash_integridade(partes: Sequence[object]) -> str:
    payload = "|".join(str(p or "").strip() for p in partes)
    return hashlib.sha256(payload.encode("utf-8")).hexdigest().upper()


class EcoTechPdf(FPDF):
    """Documento A4 corporativo da EcoTech com fonte UTF-8, marca d'água e rodapé."""

    def __init__(
        self,
        *,
        titulo_rodape: str = "EcoTech · Plataforma de Logística Reversa de REEE",
        rascunho: bool = False,
        hash_doc: str = "",
    ) -> None:
        super().__init__(orientation="P", unit="mm", format="A4")
        self._titulo_rodape = titulo_rodape
        self._rascunho = rascunho
        self._hash_doc = hash_doc
        self._familia = "Helvetica"
        self.set_margins(14, 14, 14)
        self.set_auto_page_break(auto=True, margin=19)
        self.alias_nb_pages()
        self._registrar_fontes()

    @property
    def familia(self) -> str:
        return self._familia

    def _registrar_fontes(self) -> None:
        regular = _FONTS_DIR / "PlusJakartaSans-Regular.ttf"
        bold = _FONTS_DIR / "PlusJakartaSans-Bold.ttf"
        italic_fallback = _FONTS_DIR / "PlusJakartaSans-Medium.ttf"
        if regular.exists() and bold.exists():
            self.add_font("Jakarta", "", str(regular))
            self.add_font("Jakarta", "B", str(bold))
            if italic_fallback.exists():
                self.add_font("Jakarta", "I", str(italic_fallback))
            self._familia = "Jakarta"

    def fonte(self, estilo: str = "", tamanho: float = 9.0) -> None:
        if self._familia == "Jakarta" and estilo == "BI":
            estilo = "B"
        self.set_font(self._familia, estilo, tamanho)

    def header(self) -> None:
        if self._rascunho:
            self._desenhar_marca_dagua()

    def _desenhar_marca_dagua(self) -> None:
        x_old, y_old = self.get_x(), self.get_y()
        self.set_text_color(*COR_MARCA_DAGUA)
        self.fonte("B", 46)
        with self.rotation(36, 105, 155):
            self.set_xy(15, 145)
            self.cell(180, 18, "RASCUNHO", align="C")
            self.fonte("B", 11)
            self.set_xy(15, 165)
            self.cell(
                180,
                7,
                "DOCUMENTO PRELIMINAR · PENDÊNCIAS CADASTRAIS",
                align="C",
            )
        self.set_text_color(*COR_TEXTO)
        self.set_xy(x_old, y_old)

    def footer(self) -> None:
        self.set_y(-16)
        self.set_draw_color(*COR_BORDA)
        self.set_line_width(0.25)
        self.line(14, self.get_y(), 196, self.get_y())
        self.ln(2.2)
        self.fonte("", 7.2)
        self.set_text_color(*COR_TEXTO_MUTED)
        hash_curto = f" · SHA-256: {self._hash_doc[:16]}" if self._hash_doc else ""
        self.cell(
            142,
            4.5,
            f"{self._titulo_rodape}{hash_curto}",
            align="L",
        )
        self.cell(
            40,
            4.5,
            f"Página {self.page_no()} de {{nb}}",
            align="R",
        )
        self.set_text_color(*COR_TEXTO)

    def desenhar_cabecalho_corporativo(
        self,
        *,
        tipo_documento: str,
        titulo: str,
        subtitulo: str,
        numero_doc: str,
        data_emissao: str,
        status_texto: str,
        status_alerta: bool = False,
    ) -> None:
        # Faixa superior institucional fina (2.8 mm)
        self.set_fill_color(*COR_VERDE)
        self.rect(0, 0, 210, 3.0, style="F")

        y_topo = 9.0
        # Logo EcoTech à esquerda
        if _LOGO_PATH.exists():
            try:
                self.image(str(_LOGO_PATH), x=14, y=y_topo, h=8.5)
            except Exception:
                self._escrever_marca_texto(14, y_topo)
        else:
            self._escrever_marca_texto(14, y_topo)

        # Caixa de metadados à direita
        box_x, box_y, box_w, box_h = 132, y_topo - 1, 64, 22
        self.set_fill_color(*COR_FUNDO)
        self.set_draw_color(*COR_BORDA)
        self.set_line_width(0.25)
        self.rect(box_x, box_y, box_w, box_h, style="DF")

        self.set_xy(box_x + 3, box_y + 2.2)
        self.fonte("B", 7.0)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.cell(box_w - 6, 3.6, tipo_documento.upper(), new_x="LMARGIN", new_y="NEXT")

        self.set_x(box_x + 3)
        self.fonte("B", 10.5)
        self.set_text_color(*COR_VERDE_ESCURO)
        self.cell(box_w - 6, 5.2, numero_doc, new_x="LMARGIN", new_y="NEXT")

        self.set_x(box_x + 3)
        self.fonte("", 7.4)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.cell(box_w - 6, 3.8, f"Emissão: {data_emissao}", new_x="LMARGIN", new_y="NEXT")

        # Badge de status dentro da caixa de metadados
        badge_bg = COR_AMBAR_BG if status_alerta else COR_SUCESSO_BG
        badge_fg = COR_AMBAR_TEXTO if status_alerta else COR_SUCESSO_TEXTO
        self.set_xy(box_x + 3, box_y + 15.6)
        self.set_fill_color(*badge_bg)
        self.set_text_color(*badge_fg)
        self.fonte("B", 6.8)
        self.cell(box_w - 6, 4.6, status_texto[:38], align="C", fill=True)

        # Título e subtítulo à esquerda abaixo do logo
        self.set_xy(14, y_topo + 10.5)
        self.fonte("B", 13.5)
        self.set_text_color(*COR_TEXTO)
        self.cell(114, 6.2, titulo, new_x="LMARGIN", new_y="NEXT")

        self.set_x(14)
        self.fonte("", 7.8)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.multi_cell(114, 4.0, subtitulo)

        self.set_y(max(self.get_y(), box_y + box_h) + 2.6)
        self.set_draw_color(*COR_VERDE)
        self.set_line_width(0.45)
        self.line(14, self.get_y(), 196, self.get_y())
        self.set_line_width(0.25)
        self.set_text_color(*COR_TEXTO)
        self.ln(2.6)

    def _escrever_marca_texto(self, x: float, y: float) -> None:
        self.set_xy(x, y)
        self.fonte("B", 13)
        self.set_text_color(*COR_VERDE_ESCURO)
        self.cell(50, 7, "ECOTECH")

    def faixa_aviso(self, titulo: str, detalhe: str = "", *, alerta: bool = False) -> None:
        bg = COR_AMBAR_BG if alerta else COR_VERDE_SUAVE
        fg = COR_AMBAR_TEXTO if alerta else COR_VERDE_ESCURO
        y0 = self.get_y()
        linhas_detalhe = 1 if detalhe else 0
        if detalhe and len(detalhe) > 95:
            linhas_detalhe = 2
        altura = 6.8 + (linhas_detalhe * 4.0)
        self.set_fill_color(*bg)
        self.set_draw_color(*fg)
        self.rect(14, y0, 182, altura, style="F")
        self.set_fill_color(*fg)
        self.rect(14, y0, 1.8, altura, style="F")

        self.set_xy(18.5, y0 + 1.5)
        self.fonte("B", 8.0)
        self.set_text_color(*fg)
        self.cell(174, 4.2, titulo, new_x="LMARGIN", new_y="NEXT")
        if detalhe:
            self.set_x(18.5)
            self.fonte("", 7.4)
            self.multi_cell(174, 3.8, detalhe)
        self.set_y(y0 + altura + 2.2)
        self.set_text_color(*COR_TEXTO)

    def titulo_secao(self, numero: str, titulo: str) -> None:
        if self.get_y() > 260:
            self.add_page()
        y0 = self.get_y()
        self.set_fill_color(*COR_VERDE_SUAVE)
        self.set_text_color(*COR_VERDE_ESCURO)
        self.fonte("B", 7.6)
        self.set_xy(14, y0)
        self.cell(7.2, 5.0, numero, align="C", fill=True)
        self.set_xy(23.0, y0)
        self.fonte("B", 9.2)
        self.set_text_color(*COR_TEXTO)
        self.cell(173.0, 5.0, titulo.upper(), new_x="LMARGIN", new_y="NEXT")
        self.set_draw_color(*COR_BORDA)
        self.line(14, self.get_y() + 0.6, 196, self.get_y() + 0.6)
        self.ln(2.0)

    def grade_campos(self, pares: Sequence[tuple[str, str]], colunas: int = 2) -> None:
        largura_total = 182.0
        col_w = largura_total / colunas
        for idx in range(0, len(pares), colunas):
            grupo = pares[idx : idx + colunas]
            if self.get_y() > 268:
                self.add_page()
            y_linha = self.get_y()
            max_y = y_linha + 7.8
            for c_idx, (rotulo, valor) in enumerate(grupo):
                x_col = 14.0 + c_idx * col_w
                self.set_xy(x_col, y_linha)
                self.fonte("B", 6.6)
                self.set_text_color(*COR_TEXTO_MUTED)
                self.cell(col_w - 3, 3.3, rotulo.upper())
                self.set_xy(x_col, y_linha + 3.4)
                self.fonte("", 8.2)
                self.set_text_color(*COR_TEXTO)
                self.multi_cell(col_w - 3, 3.9, str(valor or "Não informado"))
                if self.get_y() > max_y:
                    max_y = self.get_y()
            self.set_y(max_y + 1.0)

    def caixa_entidade(
        self,
        *,
        papel: str,
        nome: str,
        documento: str,
        endereco: str,
        contato: str,
        detalhes_extras: str = "",
    ) -> None:
        if self.get_y() > 250:
            self.add_page()
        y0 = self.get_y()
        linhas_extra = 1 if detalhes_extras else 0
        if detalhes_extras and len(detalhes_extras) > 95:
            linhas_extra = 2
        altura = 17.2 + (linhas_extra * 4.2)
        self.set_fill_color(*COR_FUNDO)
        self.set_draw_color(*COR_BORDA)
        self.rect(14, y0, 182, altura, style="DF")

        self.set_xy(17.5, y0 + 1.6)
        self.fonte("B", 7.0)
        self.set_text_color(*COR_VERDE_ESCURO)
        self.cell(90, 3.6, papel.upper())
        self.set_xy(112, y0 + 1.6)
        self.fonte("", 7.4)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.cell(80, 3.6, f"CPF/CNPJ: {fmt_doc(documento)}", align="R")

        self.set_xy(17.5, y0 + 5.6)
        self.fonte("B", 8.8)
        self.set_text_color(*COR_TEXTO)
        self.cell(175, 4.4, nome or "Não informado")

        self.set_xy(17.5, y0 + 10.6)
        self.fonte("", 7.6)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.cell(112, 3.8, f"Endereço: {str(endereco or 'Não informado')[:68]}")
        self.set_xy(131, y0 + 10.6)
        self.cell(61, 3.8, f"Contato: {str(contato or 'Não informado')[:32]}", align="R")

        if detalhes_extras:
            self.set_xy(17.5, y0 + 15.0)
            self.fonte("B", 7.3)
            self.set_text_color(*COR_TEXTO)
            self.multi_cell(175, 3.8, detalhes_extras)

        self.set_y(y0 + altura + 2.0)
        self.set_text_color(*COR_TEXTO)

    def desenhar_qr_vetor(
        self,
        payload: str,
        *,
        x: float,
        y: float,
        tamanho_mm: float = 22.0,
    ) -> None:
        qr = segno.make(payload, error="m")
        matriz = list(qr.matrix)
        modulos = len(matriz)
        if modulos <= 0:
            return
        celula = tamanho_mm / modulos
        self.set_fill_color(*COR_TEXTO)
        for linha_idx, linha in enumerate(matriz):
            for col_idx, ativo in enumerate(linha):
                if ativo:
                    self.rect(
                        x + col_idx * celula,
                        y + linha_idx * celula,
                        celula + 0.04,
                        celula + 0.04,
                        style="F",
                    )

    def bloco_autenticidade_qr(
        self,
        *,
        numero_doc: str,
        hash_sha256: str,
        payload_qr: str,
        nota: str,
    ) -> None:
        if self.get_y() > 254:
            self.add_page()
        y0 = self.get_y()
        altura = 21.5
        self.set_fill_color(*COR_FUNDO)
        self.set_draw_color(*COR_BORDA)
        self.rect(14, y0, 182, altura, style="DF")

        self.desenhar_qr_vetor(payload_qr, x=17, y=y0 + 2.0, tamanho_mm=17.5)

        self.set_xy(38, y0 + 2.0)
        self.fonte("B", 7.8)
        self.set_text_color(*COR_VERDE_ESCURO)
        self.cell(154, 4.0, f"REGISTRO DE AUTENTICIDADE · {numero_doc}")

        self.set_xy(38, y0 + 6.4)
        self.fonte("", 7.2)
        self.set_text_color(*COR_TEXTO_MUTED)
        self.multi_cell(154, 3.5, nota)

        self.set_xy(38, y0 + 15.0)
        self.fonte("B", 6.8)
        self.set_text_color(*COR_TEXTO)
        self.cell(154, 3.8, f"SHA-256: {hash_sha256}")

        self.set_y(y0 + altura + 1.5)
        self.set_text_color(*COR_TEXTO)

    def bytes_pdf(self) -> bytes:
        saida = self.output()
        if isinstance(saida, (bytes, bytearray)):
            return bytes(saida)
        return str(saida).encode("latin-1")
