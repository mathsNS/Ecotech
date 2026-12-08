"""Catálogo de produtos e guia técnico de classificação de dispositivos REEE."""

from __future__ import annotations

import unicodedata

AVISO_ESTIMATIVA_CATALOGO = (
    'Valores de referência calculados a partir da tabela oficial EcoTech. '
    'O crédito final é confirmado após conferência física e pesagem pela empresa parceira.'
)

ESTADOS_CONSERVACAO = (
    {
        'codigo': 'funcionando',
        'titulo': 'Funcionando',
        'multiplicador': 1.00,
        'resumo': 'Liga normalmente, tela e funções principais íntegras e sem avarias estruturais.',
    },
    {
        'codigo': 'defeito_leve',
        'titulo': 'Defeito leve',
        'multiplicador': 0.40,
        'resumo': 'Liga com pequenas falhas (bateria viciada, trincado leve, tecla ou botão com mau contato).',
    },
    {
        'codigo': 'defeito_grave',
        'titulo': 'Defeito grave',
        'multiplicador': 0.15,
        'resumo': 'Não liga, tela quebrada sem imagem ou falha de placa, mas ainda possui carcaça e peças aproveitáveis.',
    },
    {
        'codigo': 'sucata',
        'titulo': 'Sucata / Reciclagem',
        'multiplicador': 0.00,
        'resumo': 'Inservível para reuso, faltando componentes internos ou muito oxidado — destinado à reciclagem de materiais.',
    },
)

GUIA_SUBCATEGORIAS = (
    {
        'subcategoria': 'smartphone_basico',
        'categoria': 'celular',
        'categoria_label': 'Celular / Smartphone',
        'titulo': 'Smartphone Básico',
        'resumo': 'Aparelhos de entrada voltados a uso diário simples (mensagens, ligações e redes sociais).',
        'criterios': [
            'Linhas de entrada com 2 GB a 4 GB de RAM e armazenamento até 64 GB',
            'Corpo em plástico e conjunto simples de câmeras',
            'Exemplos típicos: linhas Galaxy A0x/A1x, Moto E/G básico, Redmi A/C',
        ],
        'exemplos': ['Samsung Galaxy A14 / A15', 'Motorola Moto G14 / E22', 'Xiaomi Redmi 12C / 13C'],
        'peso_medio_kg': 0.19,
    },
    {
        'subcategoria': 'smartphone_medio',
        'categoria': 'celular',
        'categoria_label': 'Celular / Smartphone',
        'titulo': 'Smartphone Intermediário',
        'resumo': 'Modelos equilibrados com tela AMOLED/Full HD, 6 GB+ de RAM e bom desempenho geral.',
        'criterios': [
            'Linhas intermediárias com 6 GB a 8 GB de RAM e 128 GB ou 256 GB',
            'Tela de alta resolução, carregamento rápido e 5G na maioria dos modelos',
            'Exemplos típicos: Galaxy A3x/A5x, Moto G5x/G8x, Redmi Note',
        ],
        'exemplos': ['Samsung Galaxy A54 / A55', 'Xiaomi Redmi Note 12 / 13', 'Motorola Moto G54 / G84'],
        'peso_medio_kg': 0.20,
    },
    {
        'subcategoria': 'smartphone_premium',
        'categoria': 'celular',
        'categoria_label': 'Celular / Smartphone',
        'titulo': 'Smartphone Premium (Android)',
        'resumo': 'Topos de linha Android com acabamento em vidro/metal, câmeras avançadas e chip flagship.',
        'criterios': [
            'Linhas flagship: Galaxy S / Z Fold / Z Flip, Motorola Edge Pro/Ultra, Xiaomi T/Ultra',
            'Acabamento premium (vidro/alumínio/titânio) e resistência à água',
            'Processadores Snapdragon série 8 / Dimensity topo de linha',
        ],
        'exemplos': ['Samsung Galaxy S22 / S23 / S24', 'Motorola Edge 40 / 50 Pro', 'Samsung Galaxy Z Flip'],
        'peso_medio_kg': 0.21,
    },
    {
        'subcategoria': 'iphone',
        'categoria': 'celular',
        'categoria_label': 'Celular / Smartphone',
        'titulo': 'iPhone (Apple)',
        'resumo': 'Toda a linha de smartphones Apple iPhone (do SE e linha numérica aos modelos Pro/Pro Max).',
        'criterios': [
            'Qualquer geração oficial Apple iPhone com sistema iOS',
            'Lembre-se de remover o iCloud / Buscar iPhone antes da entrega',
            'Modelos Pro e gerações recentes costumam ter maior potencial de reuso',
        ],
        'exemplos': ['iPhone 11 / 12', 'iPhone 13 / 14 / 15', 'iPhone SE (2ª e 3ª ger.)'],
        'peso_medio_kg': 0.19,
    },
    {
        'subcategoria': 'notebook_basico',
        'categoria': 'computador',
        'categoria_label': 'Computador',
        'titulo': 'Notebook Básico / Uso Geral',
        'resumo': 'Notebooks para estudos, trabalho de escritório, navegação e ultrabooks sem placa de vídeo gamer.',
        'criterios': [
            'Vídeo integrado (Intel UHD/Iris, AMD Radeon integrada) ou Apple Silicon de entrada',
            'Perfil fino/leve, geralmente entre 1,3 kg e 2,1 kg',
            'Inclui notebooks corporativos e domésticos de uso cotidiano',
        ],
        'exemplos': ['Dell Inspiron 15', 'Lenovo IdeaPad 3 / 1', 'Acer Aspire 5', 'MacBook Air'],
        'peso_medio_kg': 1.80,
    },
    {
        'subcategoria': 'notebook_gamer',
        'categoria': 'computador',
        'categoria_label': 'Computador',
        'titulo': 'Notebook Gamer / Workstation',
        'resumo': 'Notebooks de alto desempenho com placa de vídeo dedicada (GTX/RTX/Radeon RX) e refrigeração robusta.',
        'criterios': [
            'Placa gráfica dedicada (NVIDIA GeForce GTX/RTX, Quadro ou AMD RX)',
            'Carcaça mais espessa com saídas traseiras/laterais de ar e fonte de alta potência',
            'Peso típico acima de 2,2 kg e tela de 120 Hz/144 Hz',
        ],
        'exemplos': ['Acer Nitro 5 / Nitro V15', 'Dell G15', 'Lenovo Legion / LOQ', 'ASUS TUF / ROG'],
        'peso_medio_kg': 2.50,
    },
    {
        'subcategoria': 'desktop',
        'categoria': 'computador',
        'categoria_label': 'Computador',
        'titulo': 'Desktop / Computador de Mesa',
        'resumo': 'Gabinetes torre (CPU), computadores All-in-One e mini PCs de mesa.',
        'criterios': [
            'Gabinete com placa-mãe, fonte, processador e memórias',
            'Inclui PCs montados, corporativos (OptiPlex/ThinkCentre) e All-in-One',
            'Se descartar monitor separado, informe na descrição ou cadastre como item adicional',
        ],
        'exemplos': ['PC Torre ATX / Micro-ATX', 'Dell OptiPlex / Vostro Desktop', 'iMac / All-in-One'],
        'peso_medio_kg': 6.50,
    },
    {
        'subcategoria': 'geladeira',
        'categoria': 'eletrodomestico',
        'categoria_label': 'Eletrodoméstico',
        'titulo': 'Geladeira / Refrigerador',
        'resumo': 'Refrigeradores domésticos de 1 porta, duplex, inverse ou side-by-side e freezers.',
        'criterios': [
            'Equipamento de linha branca de grande porte (coleta domiciliar recomendada)',
            'Contém gás refrigerante e compressor que exigem destinação ambiental licenciada',
            'Descongele e esvazie completamente antes da retirada',
        ],
        'exemplos': ['Brastemp Frost Free Duplex', 'Consul 340L / 400L', 'Electrolux Inverse / Side by Side'],
        'peso_medio_kg': 58.0,
    },
    {
        'subcategoria': 'lavadora',
        'categoria': 'eletrodomestico',
        'categoria_label': 'Eletrodoméstico',
        'titulo': 'Máquina de Lavar / Lava e Seca',
        'resumo': 'Lavadoras automáticas de abertura superior, frontal (lava e seca) e tanquinhos.',
        'criterios': [
            'Equipamento de linha branca com motor, cesto metálico e placa eletrônica',
            'Desconecte mangueiras e drene a água residual antes da coleta',
            'Peso típico entre 35 kg (convencional) e 70 kg (lava e seca)',
        ],
        'exemplos': ['Brastemp 12 kg / 15 kg', 'Electrolux Essential Care', 'LG / Samsung Lava e Seca'],
        'peso_medio_kg': 45.0,
    },
    {
        'subcategoria': 'ar_condicionado',
        'categoria': 'eletrodomestico',
        'categoria_label': 'Eletrodoméstico',
        'titulo': 'Ar-condicionado',
        'resumo': 'Aparelhos de janela, portáteis ou conjuntos Split (evaporadora + condensadora).',
        'criterios': [
            'Equipamento precisa estar previamente desinstalado da parede/rede elétrica',
            'Contém cobre, alumínio, placas inverter e fluido refrigerante',
            'No modelo Split, informe se acompanha evaporadora e condensadora',
        ],
        'exemplos': ['Split Inverter 9.000 / 12.000 BTUs', 'Consul / Springer Janela', 'Ar-condicionado Portátil'],
        'peso_medio_kg': 28.0,
    },
    {
        'subcategoria': 'micro_ondas',
        'categoria': 'eletrodomestico',
        'categoria_label': 'Eletrodoméstico',
        'titulo': 'Micro-ondas',
        'resumo': 'Fornos de micro-ondas residenciais de bancada ou embutir (20 L a 38 L).',
        'criterios': [
            'Equipamento de médio porte, pode ser levado a um Ecoponto ou coletado em casa',
            'Possui transformador de alta tensão e magnetron — nunca abra a carcaça',
            'Informe se o prato giratório de vidro acompanha o aparelho',
        ],
        'exemplos': ['Electrolux 20L / 31L', 'Brastemp 32L', 'Panasonic / Consul 25L–34L'],
        'peso_medio_kg': 12.5,
    },
    {
        'subcategoria': 'tv',
        'categoria': 'eletrodomestico',
        'categoria_label': 'Eletrodoméstico',
        'titulo': 'Televisor / Smart TV',
        'resumo': 'Televisores LED, LCD, OLED, QLED e modelos antigos de tubo (CRT).',
        'criterios': [
            'Telas LCD/LED/OLED possuem placas eletrônicas e componentes com metais pesados',
            'Indique as polegadas no nome (ex.: Smart TV LG 43") para facilitar o transporte',
            'Proteja a tela se ainda estiver íntegra para manter elegibilidade ao reuso',
        ],
        'exemplos': ['Smart TV Samsung 43" / 50"', 'Smart TV LG 32" / 55"', 'TV LED TCL / Philco'],
        'peso_medio_kg': 9.5,
    },
)

MODELOS_POPULARES = (
    # Celulares — Básico
    {'id': 'mod-a15', 'nome': 'Samsung Galaxy A15', 'marca': 'Samsung', 'categoria': 'celular', 'subcategoria': 'smartphone_basico', 'peso_medio_kg': 0.20, 'keywords': 'a14 a15 a05 entrada basico'},
    {'id': 'mod-g14', 'nome': 'Motorola Moto G14', 'marca': 'Motorola', 'categoria': 'celular', 'subcategoria': 'smartphone_basico', 'peso_medio_kg': 0.18, 'keywords': 'moto g14 g04 e22 basico'},
    {'id': 'mod-r13c', 'nome': 'Xiaomi Redmi 13C', 'marca': 'Xiaomi', 'categoria': 'celular', 'subcategoria': 'smartphone_basico', 'peso_medio_kg': 0.19, 'keywords': 'redmi 12c 13c a3 basico'},
    # Celulares — Intermediário
    {'id': 'mod-a54', 'nome': 'Samsung Galaxy A54 5G', 'marca': 'Samsung', 'categoria': 'celular', 'subcategoria': 'smartphone_medio', 'peso_medio_kg': 0.20, 'keywords': 'a34 a35 a54 a55 intermediario medio'},
    {'id': 'mod-rn13', 'nome': 'Xiaomi Redmi Note 13', 'marca': 'Xiaomi', 'categoria': 'celular', 'subcategoria': 'smartphone_medio', 'peso_medio_kg': 0.19, 'keywords': 'redmi note 11 12 13 poco x5 x6'},
    {'id': 'mod-g84', 'nome': 'Motorola Moto G84 5G', 'marca': 'Motorola', 'categoria': 'celular', 'subcategoria': 'smartphone_medio', 'peso_medio_kg': 0.17, 'keywords': 'moto g54 g73 g84 intermediario'},
    # Celulares — Premium Android
    {'id': 'mod-s23', 'nome': 'Samsung Galaxy S23', 'marca': 'Samsung', 'categoria': 'celular', 'subcategoria': 'smartphone_premium', 'peso_medio_kg': 0.17, 'keywords': 's21 s22 s23 s24 ultra fe flagship'},
    {'id': 'mod-zflip', 'nome': 'Samsung Galaxy Z Flip 5', 'marca': 'Samsung', 'categoria': 'celular', 'subcategoria': 'smartphone_premium', 'peso_medio_kg': 0.19, 'keywords': 'dobravel fold flip premium'},
    {'id': 'mod-edge40', 'nome': 'Motorola Edge 40 Pro', 'marca': 'Motorola', 'categoria': 'celular', 'subcategoria': 'smartphone_premium', 'peso_medio_kg': 0.20, 'keywords': 'edge 30 40 50 ultra pro'},
    # Celulares — iPhone
    {'id': 'mod-ip11', 'nome': 'Apple iPhone 11', 'marca': 'Apple', 'categoria': 'celular', 'subcategoria': 'iphone', 'peso_medio_kg': 0.19, 'keywords': 'iphone xr 11 ios apple'},
    {'id': 'mod-ip13', 'nome': 'Apple iPhone 13', 'marca': 'Apple', 'categoria': 'celular', 'subcategoria': 'iphone', 'peso_medio_kg': 0.17, 'keywords': 'iphone 12 13 mini pro max'},
    {'id': 'mod-ip15', 'nome': 'Apple iPhone 15 Pro', 'marca': 'Apple', 'categoria': 'celular', 'subcategoria': 'iphone', 'peso_medio_kg': 0.19, 'keywords': 'iphone 14 15 16 pro max'},
    # Computadores — Notebook Básico
    {'id': 'mod-insp15', 'nome': 'Dell Inspiron 15', 'marca': 'Dell', 'categoria': 'computador', 'subcategoria': 'notebook_basico', 'peso_medio_kg': 1.75, 'keywords': 'inspiron vostro latitude notebook'},
    {'id': 'mod-idea3', 'nome': 'Lenovo IdeaPad 3', 'marca': 'Lenovo', 'categoria': 'computador', 'subcategoria': 'notebook_basico', 'peso_medio_kg': 1.65, 'keywords': 'ideapad 1 3 slim thinkpad'},
    {'id': 'mod-asp5', 'nome': 'Acer Aspire 5', 'marca': 'Acer', 'categoria': 'computador', 'subcategoria': 'notebook_basico', 'peso_medio_kg': 1.78, 'keywords': 'aspire 3 5 notebook basico'},
    {'id': 'mod-mbair', 'nome': 'Apple MacBook Air M1/M2', 'marca': 'Apple', 'categoria': 'computador', 'subcategoria': 'notebook_basico', 'peso_medio_kg': 1.29, 'keywords': 'macbook air apple notebook'},
    # Computadores — Notebook Gamer
    {'id': 'mod-nitro5', 'nome': 'Acer Nitro 5', 'marca': 'Acer', 'categoria': 'computador', 'subcategoria': 'notebook_gamer', 'peso_medio_kg': 2.50, 'keywords': 'nitro 5 v15 predator rtx gtx gamer'},
    {'id': 'mod-dellg15', 'nome': 'Dell G15 Gamer', 'marca': 'Dell', 'categoria': 'computador', 'subcategoria': 'notebook_gamer', 'peso_medio_kg': 2.65, 'keywords': 'dell g15 alienware rtx gamer'},
    {'id': 'mod-loq', 'nome': 'Lenovo LOQ / Legion 5', 'marca': 'Lenovo', 'categoria': 'computador', 'subcategoria': 'notebook_gamer', 'peso_medio_kg': 2.40, 'keywords': 'legion loq ideapad gaming rtx'},
    {'id': 'mod-tuf', 'nome': 'ASUS TUF Gaming F15', 'marca': 'ASUS', 'categoria': 'computador', 'subcategoria': 'notebook_gamer', 'peso_medio_kg': 2.30, 'keywords': 'asus tuf rog strix gamer'},
    # Computadores — Desktop
    {'id': 'mod-opti', 'nome': 'Dell OptiPlex Desktop', 'marca': 'Dell', 'categoria': 'computador', 'subcategoria': 'desktop', 'peso_medio_kg': 5.80, 'keywords': 'desktop cpu gabinete torre optiplex'},
    {'id': 'mod-pc', 'nome': 'PC Desktop Torre / Montado', 'marca': 'Diversas', 'categoria': 'computador', 'subcategoria': 'desktop', 'peso_medio_kg': 7.50, 'keywords': 'pc gamer torre gabinete computador mesa'},
    {'id': 'mod-aio', 'nome': 'Computador All-in-One / iMac', 'marca': 'Diversas', 'categoria': 'computador', 'subcategoria': 'desktop', 'peso_medio_kg': 6.20, 'keywords': 'all in one imac tudo em um'},
    # Eletrodomésticos
    {'id': 'mod-gel-br', 'nome': 'Geladeira Brastemp Frost Free Duplex', 'marca': 'Brastemp', 'categoria': 'eletrodomestico', 'subcategoria': 'geladeira', 'peso_medio_kg': 58.0, 'keywords': 'geladeira refrigerador frost free duplex consul electrolux'},
    {'id': 'mod-gel-el', 'nome': 'Geladeira Electrolux Inverse', 'marca': 'Electrolux', 'categoria': 'eletrodomestico', 'subcategoria': 'geladeira', 'peso_medio_kg': 64.0, 'keywords': 'geladeira inverse freezer duplex'},
    {'id': 'mod-lav-br', 'nome': 'Lavadora Brastemp 12 kg', 'marca': 'Brastemp', 'categoria': 'eletrodomestico', 'subcategoria': 'lavadora', 'peso_medio_kg': 42.0, 'keywords': 'maquina lavar roupa lavadora electrolux consul'},
    {'id': 'mod-lav-lg', 'nome': 'Lava e Seca LG / Samsung 11 kg', 'marca': 'LG', 'categoria': 'eletrodomestico', 'subcategoria': 'lavadora', 'peso_medio_kg': 66.0, 'keywords': 'lava e seca frontal samsung lg'},
    {'id': 'mod-ar-sp', 'nome': 'Ar-condicionado Split Inverter 12.000 BTUs', 'marca': 'Diversas', 'categoria': 'eletrodomestico', 'subcategoria': 'ar_condicionado', 'peso_medio_kg': 29.0, 'keywords': 'split inverter ar condicionado midea lg samsung gree'},
    {'id': 'mod-ar-jn', 'nome': 'Ar-condicionado de Janela 10.000 BTUs', 'marca': 'Consul', 'categoria': 'eletrodomestico', 'subcategoria': 'ar_condicionado', 'peso_medio_kg': 26.0, 'keywords': 'janela springer consul ar condicionado'},
    {'id': 'mod-mic-el', 'nome': 'Micro-ondas Electrolux 31L', 'marca': 'Electrolux', 'categoria': 'eletrodomestico', 'subcategoria': 'micro_ondas', 'peso_medio_kg': 13.0, 'keywords': 'microondas micro-ondas brastemp panasonic consul'},
    {'id': 'mod-tv-sam', 'nome': 'Smart TV Samsung 43" / 50" 4K', 'marca': 'Samsung', 'categoria': 'eletrodomestico', 'subcategoria': 'tv', 'peso_medio_kg': 9.8, 'keywords': 'smart tv televisao led 4k crystal uhd'},
    {'id': 'mod-tv-lg', 'nome': 'Smart TV LG 32" / 43" LED', 'marca': 'LG', 'categoria': 'eletrodomestico', 'subcategoria': 'tv', 'peso_medio_kg': 7.5, 'keywords': 'smart tv lg tcl philco televisao'},
)


def _normalizar(texto: str) -> str:
    bruto = unicodedata.normalize('NFKD', str(texto or '').strip().lower())
    return ''.join(ch for ch in bruto if not unicodedata.combining(ch))


def _faixa_valores(valor_sucata: float, valor_base: float) -> dict:
    sucata = round(float(valor_sucata or 0), 2)
    base = round(float(valor_base or 0), 2)
    return {
        'sucata': sucata,
        'defeito_grave': round(max(sucata, base * 0.15), 2),
        'defeito_leve': round(max(sucata, base * 0.40), 2),
        'funcionando': base,
    }


def montar_catalogo_produtos(
    dados,
    *,
    busca: str = '',
    categoria: str = '',
) -> dict:
    """Monta o catálogo completo enriquecido em tempo real pela tabela oficial de preços."""
    precos_db = {
        str(row['subcategoria']): {
            'valor_minimo_sucata': float(row['valor_minimo_sucata'] or 0),
            'valor_base_funcionando': float(row['valor_base_funcionando'] or 0),
        }
        for row in dados.buscar_tabela_precos()
    }

    cat_filtro = _normalizar(categoria)
    termo = _normalizar(busca)

    subcategorias_por_chave = {}
    subcategorias_lista = []
    for item in GUIA_SUBCATEGORIAS:
        preco = precos_db.get(
            item['subcategoria'],
            {'valor_minimo_sucata': 10.0, 'valor_base_funcionando': 200.0},
        )
        enriquecida = {
            **item,
            'faixa_valores': _faixa_valores(
                preco['valor_minimo_sucata'],
                preco['valor_base_funcionando'],
            ),
        }
        subcategorias_por_chave[item['subcategoria']] = enriquecida

        if cat_filtro and item['categoria'] != cat_filtro:
            continue
        if termo:
            alvo = _normalizar(
                ' '.join(
                    [
                        item['subcategoria'],
                        item['titulo'],
                        item['categoria_label'],
                        item['resumo'],
                        *item['criterios'],
                        *item['exemplos'],
                    ]
                )
            )
            if termo not in alvo:
                continue
        subcategorias_lista.append(enriquecida)

    modelos_lista = []
    for mod in MODELOS_POPULARES:
        sub = subcategorias_por_chave.get(mod['subcategoria'])
        if not sub:
            continue
        if cat_filtro and mod['categoria'] != cat_filtro:
            continue
        if termo:
            alvo = _normalizar(
                f"{mod['nome']} {mod['marca']} {mod['keywords']} {sub['titulo']} {sub['categoria_label']}"
            )
            if termo not in alvo:
                continue
        modelos_lista.append({
            'id': mod['id'],
            'nome': mod['nome'],
            'marca': mod['marca'],
            'categoria': mod['categoria'],
            'categoria_label': sub['categoria_label'],
            'subcategoria': mod['subcategoria'],
            'subcategoria_titulo': sub['titulo'],
            'peso_medio_kg': mod['peso_medio_kg'],
            'faixa_valores': sub['faixa_valores'],
        })

    return {
        'aviso_estimativa': AVISO_ESTIMATIVA_CATALOGO,
        'estados_conservacao': list(ESTADOS_CONSERVACAO),
        'subcategorias': subcategorias_lista,
        'modelos': modelos_lista,
    }
