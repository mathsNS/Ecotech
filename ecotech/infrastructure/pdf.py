"""Geração de documentos PDF corporativos da EcoTech.

Contempla:
- MTR (Manifesto de Transporte de Resíduos) — Lei nº 12.305/2010 (PNRS)
- CDF (Certificado de Destinação Final) — comprovação ambiental para cidadão e empresa
- Relatório Ambiental PNRS & ESG consolidado por período
"""

from __future__ import annotations

from datetime import datetime
from typing import Iterable

from .pdf_base import (
    COR_BORDA,
    COR_FUNDO,
    COR_TEXTO,
    COR_TEXTO_MUTED,
    COR_VERDE,
    COR_VERDE_ESCURO,
    COR_VERDE_SUAVE,
    EcoTechPdf,
    classificar_residuo_ibama,
    fmt_data_br,
    fmt_doc,
    fmt_num,
    gerar_hash_integridade,
)


def _obter_metodo_tratamento(sol) -> str:
    if getattr(sol, "metodo_tratamento", None):
        return sol.metodo_tratamento.obter_nome()
    if getattr(sol, "metodo_tratamento_str", None):
        return str(sol.metodo_tratamento_str)
    return "A definir"


def _descricao_metodo(metodo: str) -> str:
    norm = (metodo or "").lower()
    if "recicl" in norm:
        return (
            "Desmontagem técnica e separação de frações metálicas, poliméricas e "
            "placas eletrônicas para reinserção como matéria-prima secundária."
        )
    if "reuso" in norm or "reutil" in norm:
        return (
            "Triagem funcional, higienização segura de dados e recondicionamento "
            "para extensão de vida útil e economia circular."
        )
    if "descarte" in norm or "controlado" in norm:
        return (
            "Encaminhamento de componentes inservíveis ou perigosos para unidade "
            "licenciada com controle ambiental de metais pesados."
        )
    return "Destinação ambientalmente adequada conforme diretrizes da PNRS (Lei nº 12.305/2010)."


def _desenhar_tabela_residuos(pdf: EcoTechPdf, sol) -> None:
    larguras = [54, 24, 38, 14, 25, 27]  # soma = 182 mm
    cabecalhos = [
        "Equipamento / Resíduo",
        "Cód. IBAMA",
        "Classe NBR 10004",
        "Qtd.",
        "Peso unit.",
        "Peso total",
    ]
    alinhamentos = ["L", "C", "L", "C", "R", "R"]

    pdf.set_fill_color(*COR_VERDE_ESCURO)
    pdf.set_text_color(255, 255, 255)
    pdf.fonte("B", 7.2)
    for w, titulo, align in zip(larguras, cabecalhos, alinhamentos):
        pdf.cell(w, 6.0, titulo, align=align, fill=True)
    pdf.ln()

    pdf.set_text_color(*COR_TEXTO)
    itens = list(getattr(sol, "itens", None) or [])
    if not itens:
        pdf.set_fill_color(*COR_FUNDO)
        pdf.fonte("", 8.0)
        pdf.cell(182, 7.0, "Nenhum equipamento listado.", align="C", fill=True)
        pdf.ln()
    else:
        for idx, item in enumerate(itens):
            if pdf.get_y() > 262:
                pdf.add_page()
                pdf.set_fill_color(*COR_VERDE_ESCURO)
                pdf.set_text_color(255, 255, 255)
                pdf.fonte("B", 7.4)
                for w, titulo, align in zip(larguras, cabecalhos, alinhamentos):
                    pdf.cell(w, 6.8, titulo, align=align, fill=True)
                pdf.ln()
                pdf.set_text_color(*COR_TEXTO)

            disp = item.dispositivo
            nome = str(getattr(disp, "nome", "Equipamento eletrônico"))[:34]
            cat = " ".join(
                str(p)
                for p in (
                    getattr(disp, "categoria", None),
                    getattr(disp, "tipo", None),
                    type(disp).__name__,
                    nome,
                )
                if p
            )
            cod_ibama, classe = classificar_residuo_ibama(cat)
            peso_unit = float(getattr(disp, "peso_kg", 0) or 0)
            peso_tot = float(item.calcular_peso_total())
            fill = idx % 2 == 1
            pdf.set_fill_color(*(COR_FUNDO if fill else (255, 255, 255)))
            pdf.set_draw_color(*COR_BORDA)
            pdf.fonte("", 7.8)
            valores = [
                nome,
                cod_ibama,
                classe,
                str(item.quantidade),
                f"{fmt_num(peso_unit, 2)} kg",
                f"{fmt_num(peso_tot, 2)} kg",
            ]
            for w, val, align in zip(larguras, valores, alinhamentos):
                pdf.cell(w, 5.6, val, border="B", align=align, fill=fill)
            pdf.ln()

    peso_total = float(sol.calcular_peso_total())
    peso_confirmado = getattr(sol, "peso_confirmado_kg", None)
    rotulo_total = (
        f"Peso total aferido na balança: {fmt_num(peso_confirmado, 2)} kg"
        if peso_confirmado is not None
        else f"Peso total estimado: {fmt_num(peso_total, 2)} kg"
    )
    pdf.set_fill_color(*COR_VERDE_SUAVE)
    pdf.set_text_color(*COR_VERDE_ESCURO)
    pdf.fonte("B", 8.2)
    pdf.cell(182, 6.4, f"{rotulo_total}  ", align="R", fill=True)
    pdf.ln(7.6)
    pdf.set_text_color(*COR_TEXTO)


def _desenhar_assinaturas(pdf: EcoTechPdf) -> None:
    if pdf.get_y() > 252:
        pdf.add_page()
    y0 = pdf.get_y() + 7.5
    blocos = [
        (14.0, "Gerador dos Resíduos", "Assinatura / Data"),
        (76.5, "Transportador Responsável", "Motorista / Conferência"),
        (139.0, "Receptor / Destinador Final", "Carimbo / Resp. Técnico"),
    ]
    pdf.set_draw_color(*COR_TEXTO_MUTED)
    for x, titulo, sub in blocos:
        pdf.line(x, y0, x + 56.5, y0)
        pdf.set_xy(x, y0 + 1.4)
        pdf.fonte("B", 7.4)
        pdf.set_text_color(*COR_TEXTO)
        pdf.cell(56.5, 3.6, titulo, align="C")
        pdf.set_xy(x, y0 + 5.0)
        pdf.fonte("", 6.6)
        pdf.set_text_color(*COR_TEXTO_MUTED)
        pdf.cell(56.5, 3.4, sub, align="C")
    pdf.set_y(y0 + 10.0)
    pdf.set_text_color(*COR_TEXTO)


def gerar_mtr(
    sol,
    cadastro_operacional: dict | None = None,
    prontidao_mtr: dict | None = None,
    protocolo_sinir: str | None = None,
) -> bytes:
    """Gera o Manifesto de Transporte de Resíduos (MTR) em padrão corporativo moderno."""
    cad = cadastro_operacional or getattr(sol, "_mtr_cadastro_operacional", None) or {}
    pront = prontidao_mtr or getattr(sol, "_mtr_prontidao", None)
    proto = str(protocolo_sinir or getattr(sol, "_mtr_protocolo_sinir", None) or "").strip()

    numero_mtr = f"MTR-{sol.id[:8].upper()}"
    agora = datetime.now()
    data_emissao = fmt_data_br(agora, incluir_hora=True)
    eh_rascunho = bool(pront is not None and not pront.get("pronto") and not proto)

    if proto:
        proto_label = proto if proto.upper().startswith("SINIR") else f"SINIR {proto}"
        status_badge = f"EMITIDO · {proto_label[:26]}"
        status_alerta = False
    elif eh_rascunho:
        status_badge = "RASCUNHO · PENDÊNCIAS"
        status_alerta = True
    else:
        status_badge = "PRONTO PARA EMISSÃO"
        status_alerta = False

    peso_ref = getattr(sol, "peso_confirmado_kg", None)
    if peso_ref is None:
        peso_ref = sol.calcular_peso_total()
    hash_doc = gerar_hash_integridade(
        [
            "MTR",
            numero_mtr,
            sol.id,
            getattr(sol.usuario, "id", ""),
            f"{float(peso_ref):.3f}",
            proto or status_badge,
        ]
    )

    pdf = EcoTechPdf(
        titulo_rodape=f"EcoTech · {numero_mtr} · PNRS (Lei nº 12.305/2010)",
        rascunho=eh_rascunho,
        hash_doc=hash_doc,
    )
    pdf.add_page()
    pdf.desenhar_cabecalho_corporativo(
        tipo_documento="Manifesto de Transporte",
        titulo="Manifesto de Transporte de Resíduos (MTR)",
        subtitulo="Logística Reversa de REEE · Lei nº 12.305/2010",
        numero_doc=numero_mtr,
        data_emissao=data_emissao,
        status_texto=status_badge,
        status_alerta=status_alerta,
    )

    if proto:
        pdf.faixa_aviso(
            f"MTR formalmente vinculado ao protocolo SINIR: {proto}",
            "Documento apto para conferência documental, auditoria ambiental e rastreabilidade PNRS.",
            alerta=False,
        )
    elif eh_rascunho:
        pendencias = ", ".join(str(p) for p in (pront.get("pendencias") or [])[:4])
        pdf.faixa_aviso(
            "MTR em modo RASCUNHO — pendências no cadastro operacional da empresa",
            f"Pendências identificadas: {pendencias}"
            if pendencias
            else "Complete os dados de licença ambiental, frota, motoristas e destinador para emissão formal.",
            alerta=True,
        )
    else:
        pdf.faixa_aviso(
            "MTR pronto para emissão formal (cadastro operacional completo)",
            "Após protocolar no SINIR/órgão ambiental, registre o número do protocolo no painel EcoTech.",
            alerta=False,
        )

    registro = getattr(sol, "_mtr_registro", {}) or {}
    empresa = getattr(sol, "_mtr_empresa", {}) or {}
    base = getattr(sol, "_mtr_base", {}) or {}
    tipo_gerador = sol.usuario.obter_tipo().lower()
    total_volumes = sum(int(getattr(i, "quantidade", 0) or 0) for i in (sol.itens or []))
    situacao_peso = (
        "Aferido na balança"
        if getattr(sol, "peso_confirmado_kg", None) is not None
        else "Estimado (aferição pendente)"
    )

    pdf.titulo_secao("01", "Identificação da Movimentação e Classificação")
    pdf.grade_campos(
        [
            ("Tipo de Resíduo", "REEE (Eletroeletrônicos)"),
            ("Origem", "Residencial (Cidadão)" if "cidad" in tipo_gerador else "Comercial / Corporativa"),
            ("Estado / Acondicionamento", "Sólido · Embalado"),
            ("Volumes / Unidade", f"{total_volumes} volume(s) · kg"),
            ("Peso Consolidado", f"{fmt_num(peso_ref, 3)} kg"),
            ("Situação da Pesagem", situacao_peso),
        ],
        colunas=3,
    )

    pdf.titulo_secao("02", "Relação de Resíduos Transportados (IBAMA / NBR 10004)")
    _desenhar_tabela_residuos(pdf, sol)

    estado = sol.estado.obter_nome()
    metodo = _obter_metodo_tratamento(sol)
    impacto = float(sol.calcular_impacto_total())

    pdf.titulo_secao("03", "Tratamento e Destinação Ambiental")
    pdf.grade_campos(
        [
            ("Status da Operação", estado),
            ("Método de Destinação", metodo),
            ("Impacto Ambiental Evitado", f"{fmt_num(impacto, 2)} kg de CO₂ equivalente"),
            ("Protocolo SINIR", proto or "Não informado"),
        ],
        colunas=2,
    )
    pdf.fonte("I", 7.6)
    pdf.set_text_color(*COR_TEXTO_MUTED)
    pdf.multi_cell(182, 3.8, f"Diretriz técnica: {_descricao_metodo(metodo)}")
    pdf.ln(2.2)
    pdf.set_text_color(*COR_TEXTO)

    pdf.titulo_secao("04", "Participantes da Cadeia de Logística Reversa")
    doc_gerador = getattr(sol.usuario, "cpf", None) or getattr(sol.usuario, "cnpj", None) or ""
    pdf.caixa_entidade(
        papel="Gerador dos Resíduos",
        nome=sol.usuario.nome,
        documento=doc_gerador,
        endereco=registro.get("endereco_coleta") or "Endereço registrado na coleta",
        contato=registro.get("nome_contato") or getattr(sol.usuario, "email", "Não informado"),
    )

    razao_empresa = (
        empresa.get("razao_social")
        or empresa.get("nome")
        or (sol.ponto_coleta.nome if sol.ponto_coleta else "Empresa parceira EcoTech")
    )
    cnpj_empresa = empresa.get("cnpj") or ""
    endereco_operacional = (
        base.get("endereco")
        or (sol.ponto_coleta.endereco if sol.ponto_coleta else "Não cadastrado")
    )
    contato_empresa = (
        cad.get("telefone_operacional")
        or empresa.get("email")
        or "Não cadastrado"
    )
    frota = cad.get("frota") or []
    motoristas = cad.get("motoristas") or []
    placa = (frota[0].get("placa") if frota and isinstance(frota[0], dict) else "") or ""
    modelo_veic = (frota[0].get("modelo") if frota and isinstance(frota[0], dict) else "") or ""
    motorista = (motoristas[0].get("nome") if motoristas and isinstance(motoristas[0], dict) else "") or ""
    veiculo_txt = f"{placa} ({modelo_veic})" if placa and modelo_veic else (placa or "[PENDENTE]")
    extras_transp = (
        f"Motorista: {motorista or '[PENDENTE]'}  ·  Veículo / Placa: {veiculo_txt}"
    )
    pdf.caixa_entidade(
        papel="Transportador",
        nome=razao_empresa,
        documento=cnpj_empresa,
        endereco=endereco_operacional,
        contato=contato_empresa,
        detalhes_extras=extras_transp,
    )

    dest_nome = cad.get("destinador_nome") or razao_empresa
    dest_cnpj = cad.get("destinador_cnpj") or cnpj_empresa
    lic_num = cad.get("destinador_licenca") or cad.get("licenca_ambiental_numero") or ""
    lic_val = fmt_data_br(cad.get("licenca_ambiental_validade")) if cad.get("licenca_ambiental_validade") else ""
    resp_tec = cad.get("responsavel_tecnico") or ""
    extras_dest = (
        f"Licença ambiental: {lic_num or '[PENDENTE]'}"
        + (f" (Validade: {lic_val})" if lic_val else "")
        + (f"  ·  Resp. Técnico: {resp_tec}" if resp_tec else "")
    )
    pdf.caixa_entidade(
        papel="Receptor / Destinador Final",
        nome=dest_nome,
        documento=dest_cnpj,
        endereco=endereco_operacional,
        contato=contato_empresa,
        detalhes_extras=extras_dest,
    )

    pdf.titulo_secao("05", "Declaração Legal PNRS e Assinaturas")
    pdf.fonte("", 7.6)
    pdf.set_text_color(*COR_TEXTO_MUTED)
    pdf.multi_cell(
        182,
        3.8,
        "Os signatários declaram a veracidade das informações registradas neste Manifesto e comprometem-se "
        "com a destinação ambientalmente adequada dos resíduos eletroeletrônicos descritos, nos termos da "
        "Política Nacional de Resíduos Sólidos (Lei nº 12.305/2010) e do Decreto nº 10.240/2020.",
    )
    _desenhar_assinaturas(pdf)

    payload_qr = f"ECOTECH|MTR|{numero_mtr}|{sol.id}|{hash_doc[:16]}"
    pdf.bloco_autenticidade_qr(
        numero_doc=numero_mtr,
        hash_sha256=hash_doc,
        payload_qr=payload_qr,
        nota=(
            "Escaneie o QR Code para conferir o identificador do manifesto e a assinatura criptográfica "
            "gerada pela plataforma EcoTech no momento da emissão."
        ),
    )
    return pdf.bytes_pdf()


def gerar_cdf(
    sol,
    cadastro_operacional: dict | None = None,
    protocolo_sinir: str | None = None,
) -> bytes:
    """Gera o Certificado de Destinação Final (CDF) para Cidadão e Empresa."""
    cad = cadastro_operacional or getattr(sol, "_mtr_cadastro_operacional", None) or {}
    proto = str(protocolo_sinir or getattr(sol, "_mtr_protocolo_sinir", None) or "").strip()
    empresa = getattr(sol, "_mtr_empresa", {}) or {}
    base = getattr(sol, "_mtr_base", {}) or {}

    numero_cdf = f"CDF-{sol.id[:8].upper()}"
    numero_mtr = f"MTR-{sol.id[:8].upper()}"
    agora = datetime.now()
    data_emissao = fmt_data_br(agora, incluir_hora=True)
    peso_ref = getattr(sol, "peso_confirmado_kg", None)
    if peso_ref is None:
        peso_ref = sol.calcular_peso_total()
    impacto = float(sol.calcular_impacto_total())
    metodo = _obter_metodo_tratamento(sol)

    hash_doc = gerar_hash_integridade(
        [
            "CDF",
            numero_cdf,
            sol.id,
            getattr(sol.usuario, "id", ""),
            f"{float(peso_ref):.3f}",
            metodo,
            proto,
        ]
    )

    pdf = EcoTechPdf(
        titulo_rodape=f"EcoTech · {numero_cdf} · Certificado de Destinação Final",
        rascunho=False,
        hash_doc=hash_doc,
    )
    pdf.add_page()
    pdf.desenhar_cabecalho_corporativo(
        tipo_documento="Certificado Ambiental",
        titulo="Certificado de Destinação Final (CDF)",
        subtitulo="Comprovação de Destinação Ambientalmente Adequada de REEE · Lei nº 12.305/2010",
        numero_doc=numero_cdf,
        data_emissao=data_emissao,
        status_texto="DESTINAÇÃO CERTIFICADA",
        status_alerta=False,
    )

    razao_empresa = (
        cad.get("destinador_nome")
        or empresa.get("razao_social")
        or empresa.get("nome")
        or (sol.ponto_coleta.nome if sol.ponto_coleta else "Empresa parceira EcoTech")
    )
    cnpj_dest = cad.get("destinador_cnpj") or empresa.get("cnpj") or ""
    licenca = cad.get("destinador_licenca") or cad.get("licenca_ambiental_numero") or "Conforme cadastro ativo"

    # Declaração principal em destaque suave
    y0 = pdf.get_y()
    pdf.set_fill_color(*COR_VERDE_SUAVE)
    pdf.rect(14, y0, 182, 22, style="F")
    pdf.set_fill_color(*COR_VERDE)
    pdf.rect(14, y0, 2.2, 22, style="F")
    pdf.set_xy(19.5, y0 + 3.2)
    pdf.fonte("B", 9.0)
    pdf.set_text_color(*COR_VERDE_ESCURO)
    pdf.cell(172, 4.8, "DECLARAÇÃO DE DESTINAÇÃO AMBIENTAL", new_x="LMARGIN", new_y="NEXT")
    pdf.set_x(19.5)
    pdf.fonte("", 8.3)
    pdf.set_text_color(*COR_TEXTO)
    pdf.multi_cell(
        172,
        4.3,
        f"Certificamos que os equipamentos eletroeletrônicos encaminhados por {sol.usuario.nome} "
        f"foram recebidos e destinados pela unidade {razao_empresa} por meio de {metodo}, "
        "em conformidade com a Política Nacional de Resíduos Sólidos (Lei nº 12.305/2010).",
    )
    pdf.set_y(y0 + 26.0)

    # 4 KPIs em grade horizontal
    kpis = [
        ("PESO DESTINADO", f"{fmt_num(peso_ref, 2)} kg"),
        ("CO₂ EVITADO", f"{fmt_num(impacto, 2)} kg"),
        ("DESTINAÇÃO", metodo),
        ("REFERÊNCIA MTR", proto or numero_mtr),
    ]
    y_kpi = pdf.get_y()
    w_kpi = (182 - 9) / 4
    for i, (rot, val) in enumerate(kpis):
        x_k = 14 + i * (w_kpi + 3)
        pdf.set_fill_color(*COR_FUNDO)
        pdf.set_draw_color(*COR_BORDA)
        pdf.rect(x_k, y_kpi, w_kpi, 17, style="DF")
        pdf.set_xy(x_k + 3, y_kpi + 2.8)
        pdf.fonte("B", 6.5)
        pdf.set_text_color(*COR_TEXTO_MUTED)
        pdf.cell(w_kpi - 6, 3.6, rot)
        pdf.set_xy(x_k + 3, y_kpi + 8.0)
        pdf.fonte("B", 9.4)
        pdf.set_text_color(*COR_VERDE_ESCURO)
        pdf.cell(w_kpi - 6, 5.4, str(val)[:20])
    pdf.set_y(y_kpi + 21.5)
    pdf.set_text_color(*COR_TEXTO)

    pdf.titulo_secao("01", "Equipamentos Certificados")
    _desenhar_tabela_residuos(pdf, sol)

    pdf.titulo_secao("02", "Identificação do Gerador e do Destinador Final")
    doc_gerador = getattr(sol.usuario, "cpf", None) or getattr(sol.usuario, "cnpj", None) or ""
    pdf.caixa_entidade(
        papel="Gerador / Titular do Descarte",
        nome=sol.usuario.nome,
        documento=doc_gerador,
        endereco=(getattr(sol, "_mtr_registro", {}) or {}).get("endereco_coleta") or "Registrado na EcoTech",
        contato=getattr(sol.usuario, "email", "Não informado"),
    )
    pdf.caixa_entidade(
        papel="Unidade Destinadora Responsável",
        nome=razao_empresa,
        documento=cnpj_dest,
        endereco=base.get("endereco") or (sol.ponto_coleta.endereco if sol.ponto_coleta else "Não informado"),
        contato=cad.get("telefone_operacional") or empresa.get("email") or "Não informado",
        detalhes_extras=f"Licença Ambiental: {licenca}"
        + (f"  ·  Responsável Técnico: {cad.get('responsavel_tecnico')}" if cad.get("responsavel_tecnico") else ""),
    )

    payload_qr = f"ECOTECH|CDF|{numero_cdf}|{sol.id}|{hash_doc[:16]}"
    pdf.bloco_autenticidade_qr(
        numero_doc=numero_cdf,
        hash_sha256=hash_doc,
        payload_qr=payload_qr,
        nota=(
            "Este Certificado de Destinação Final possui integridade verificável via hash SHA-256 "
            "e vinculação ao Manifesto de Transporte de Resíduos correspondente."
        ),
    )
    return pdf.bytes_pdf()


def gerar_relatorio_pnrs_pdf(
    *,
    empresa_nome: str,
    empresa_cnpj: str | None,
    periodo_inicio: str | None,
    periodo_fim: str | None,
    resumo: dict,
    operacoes: Iterable[dict],
    categorias: Iterable[dict] | None = None,
) -> bytes:
    """Gera o Relatório Ambiental Consolidado PNRS & ESG em PDF corporativo."""
    ops = list(operacoes or [])
    cats = list(categorias or [])
    agora = datetime.now()
    numero_rel = f"PNRS-{agora.strftime('%Y%m%d-%H%M')}"
    data_emissao = fmt_data_br(agora, incluir_hora=True)

    if periodo_inicio or periodo_fim:
        p_ini = fmt_data_br(periodo_inicio) if periodo_inicio else "Início"
        p_fim = fmt_data_br(periodo_fim) if periodo_fim else "Atual"
        periodo_label = f"{p_ini} até {p_fim}"
    else:
        periodo_label = "Todo o histórico operacional"

    peso_total = float(resumo.get("peso_total_kg", 0) or 0)
    co2_total = float(resumo.get("impacto_evitado_kg", 0) or 0)
    total_ops = int(resumo.get("total_operacoes", len(ops)) or 0)
    finalizadas = int(resumo.get("finalizadas", 0) or 0)
    taxa_conclusao = (finalizadas / total_ops * 100.0) if total_ops > 0 else 0.0

    hash_doc = gerar_hash_integridade(
        [
            "PNRS",
            numero_rel,
            empresa_nome,
            empresa_cnpj or "",
            periodo_label,
            f"{peso_total:.2f}",
            str(total_ops),
        ]
    )

    pdf = EcoTechPdf(
        titulo_rodape=f"EcoTech · {numero_rel} · Relatório Ambiental PNRS & ESG",
        rascunho=False,
        hash_doc=hash_doc,
    )
    pdf.add_page()
    pdf.desenhar_cabecalho_corporativo(
        tipo_documento="Relatório PNRS / ESG",
        titulo="Relatório Ambiental Consolidado (PNRS)",
        subtitulo="Indicadores de Logística Reversa, Rastreabilidade e Desempenho ESG · Lei nº 12.305/2010",
        numero_doc=numero_rel,
        data_emissao=data_emissao,
        status_texto="CONSOLIDADO OFICIAL",
        status_alerta=False,
    )

    pdf.titulo_secao("01", "Identificação da Organização e Período")
    pdf.grade_campos(
        [
            ("Organização / Razão Social", empresa_nome or "EcoTech Operação"),
            ("CNPJ", fmt_doc(empresa_cnpj)),
            ("Período Analisado", periodo_label),
            ("Data de Consolidação", data_emissao),
        ],
        colunas=2,
    )

    # 4 KPIs executivos
    kpis = [
        ("PESO DESTINADO", f"{fmt_num(peso_total, 1)} kg"),
        ("CO₂ EVITADO", f"{fmt_num(co2_total, 1)} kg"),
        ("OPERAÇÕES", f"{finalizadas} / {total_ops}"),
        ("TAXA CONCLUSÃO", f"{fmt_num(taxa_conclusao, 0)}%"),
    ]
    y_kpi = pdf.get_y()
    w_kpi = (182 - 9) / 4
    for i, (rot, val) in enumerate(kpis):
        x_k = 14 + i * (w_kpi + 3)
        pdf.set_fill_color(*COR_VERDE_SUAVE if i < 2 else COR_FUNDO)
        pdf.set_draw_color(*COR_BORDA)
        pdf.rect(x_k, y_kpi, w_kpi, 18, style="DF")
        pdf.set_xy(x_k + 3, y_kpi + 3.0)
        pdf.fonte("B", 6.6)
        pdf.set_text_color(*COR_TEXTO_MUTED)
        pdf.cell(w_kpi - 6, 3.6, rot)
        pdf.set_xy(x_k + 3, y_kpi + 8.4)
        pdf.fonte("B", 10.5)
        pdf.set_text_color(*COR_VERDE_ESCURO)
        pdf.cell(w_kpi - 6, 5.8, val)
    pdf.set_y(y_kpi + 23.0)
    pdf.set_text_color(*COR_TEXTO)

    if cats:
        pdf.titulo_secao("02", "Distribuição Ambiental por Categoria de Resíduo")
        max_peso = max((float(c.get("peso_kg", 0) or 0) for c in cats), default=1.0) or 1.0
        for cat in cats[:8]:
            nome = str(cat.get("categoria") or cat.get("nome") or "Outros")
            peso = float(cat.get("peso_kg", 0) or 0)
            qtd = int(cat.get("quantidade", 0) or 0)
            pct = (peso / peso_total * 100.0) if peso_total > 0 else 0.0
            y_bar = pdf.get_y()
            pdf.set_xy(14, y_bar)
            pdf.fonte("B", 7.8)
            pdf.set_text_color(*COR_TEXTO)
            pdf.cell(58, 5.2, nome[:32])
            # Barra proporcional
            bar_x, bar_w = 74.0, 74.0
            pdf.set_fill_color(*COR_FUNDO)
            pdf.rect(bar_x, y_bar + 1.1, bar_w, 3.2, style="F")
            pdf.set_fill_color(*COR_VERDE)
            pdf.rect(bar_x, y_bar + 1.1, max(1.5, bar_w * (peso / max_peso)), 3.2, style="F")
            pdf.set_xy(151, y_bar)
            pdf.fonte("", 7.6)
            pdf.set_text_color(*COR_TEXTO_MUTED)
            pdf.cell(45, 5.2, f"{fmt_num(peso, 1)} kg ({fmt_num(pct, 0)}%) · {qtd} un.", align="R")
            pdf.ln(6.2)
        pdf.ln(2.5)

    sec_ops = "03" if cats else "02"
    pdf.titulo_secao(sec_ops, f"Detalhamento de Operações do Período ({len(ops)})")
    larguras = [26, 23, 45, 32, 24, 32]  # soma = 182 mm
    headers = ["MTR / ID", "Data", "Gerador", "Destinação", "Peso", "SINIR / Status"]
    aligns = ["L", "C", "L", "L", "R", "C"]

    def _cab_ops() -> None:
        pdf.set_fill_color(*COR_VERDE_ESCURO)
        pdf.set_text_color(255, 255, 255)
        pdf.fonte("B", 7.3)
        for w, h, a in zip(larguras, headers, aligns):
            pdf.cell(w, 6.6, h, align=a, fill=True)
        pdf.ln()
        pdf.set_text_color(*COR_TEXTO)

    _cab_ops()
    if not ops:
        pdf.set_fill_color(*COR_FUNDO)
        pdf.fonte("", 8.0)
        pdf.cell(182, 7.2, "Nenhuma operação registrada no período selecionado.", align="C", fill=True)
        pdf.ln(9.0)
    else:
        for idx, op in enumerate(ops[:120]):
            if pdf.get_y() > 262:
                pdf.add_page()
                _cab_ops()
            fill = idx % 2 == 1
            pdf.set_fill_color(*(COR_FUNDO if fill else (255, 255, 255)))
            pdf.set_draw_color(*COR_BORDA)
            pdf.fonte("", 7.4)
            oid = str(op.get("id") or "")[:8].upper()
            data_txt = fmt_data_br(op.get("concluida_em") or op.get("data_criacao") or "")
            cid = str(op.get("cidadao") or "-")[:24]
            trat = str(op.get("metodo_tratamento") or op.get("estado") or "-")[:18]
            peso_op = fmt_num(op.get("peso_kg", 0), 2)
            sinir = str(op.get("mtr_protocolo_sinir") or op.get("estado") or "-")[:18]
            vals = [f"MTR-{oid}", data_txt, cid, trat, f"{peso_op} kg", sinir]
            for w, v, a in zip(larguras, vals, aligns):
                pdf.cell(w, 6.1, v, border="B", align=a, fill=fill)
            pdf.ln()
        pdf.ln(4.0)

    payload_qr = f"ECOTECH|PNRS|{numero_rel}|{fmt_num(peso_total, 1)}kg|{hash_doc[:16]}"
    pdf.bloco_autenticidade_qr(
        numero_doc=numero_rel,
        hash_sha256=hash_doc,
        payload_qr=payload_qr,
        nota=(
            "Relatório consolidado diretamente da base auditável EcoTech. "
            "Pode ser utilizado em prestações de contas ESG, auditorias internas e relatórios anuais PNRS."
        ),
    )
    return pdf.bytes_pdf()
