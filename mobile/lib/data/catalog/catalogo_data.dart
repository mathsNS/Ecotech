class FaixaValoresCatalogo {
  const FaixaValoresCatalogo({
    required this.sucata,
    required this.defeitoGrave,
    required this.defeitoLeve,
    required this.funcionando,
  });

  final double sucata;
  final double defeitoGrave;
  final double defeitoLeve;
  final double funcionando;

  double valorParaEstado(String codigo) => switch (codigo) {
    'funcionando' => funcionando,
    'defeito_leve' => defeitoLeve,
    'defeito_grave' => defeitoGrave,
    _ => sucata,
  };

  factory FaixaValoresCatalogo.fromJson(Map<String, dynamic> json) =>
      FaixaValoresCatalogo(
        sucata: (json['sucata'] as num?)?.toDouble() ?? 0,
        defeitoGrave: (json['defeito_grave'] as num?)?.toDouble() ?? 0,
        defeitoLeve: (json['defeito_leve'] as num?)?.toDouble() ?? 0,
        funcionando: (json['funcionando'] as num?)?.toDouble() ?? 0,
      );
}

class EstadoConservacaoCatalogo {
  const EstadoConservacaoCatalogo({
    required this.codigo,
    required this.titulo,
    required this.multiplicador,
    required this.resumo,
  });

  final String codigo;
  final String titulo;
  final double multiplicador;
  final String resumo;

  factory EstadoConservacaoCatalogo.fromJson(Map<String, dynamic> json) =>
      EstadoConservacaoCatalogo(
        codigo: '${json['codigo'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        multiplicador: (json['multiplicador'] as num?)?.toDouble() ?? 0,
        resumo: '${json['resumo'] ?? ''}',
      );
}

class SubcategoriaCatalogo {
  const SubcategoriaCatalogo({
    required this.subcategoria,
    required this.categoria,
    required this.categoriaLabel,
    required this.titulo,
    required this.resumo,
    required this.criterios,
    required this.exemplos,
    required this.pesoMedioKg,
    required this.faixaValores,
  });

  final String subcategoria;
  final String categoria;
  final String categoriaLabel;
  final String titulo;
  final String resumo;
  final List<String> criterios;
  final List<String> exemplos;
  final double pesoMedioKg;
  final FaixaValoresCatalogo faixaValores;

  factory SubcategoriaCatalogo.fromJson(Map<String, dynamic> json) =>
      SubcategoriaCatalogo(
        subcategoria: '${json['subcategoria'] ?? ''}',
        categoria: '${json['categoria'] ?? ''}',
        categoriaLabel: '${json['categoria_label'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        resumo: '${json['resumo'] ?? ''}',
        criterios: (json['criterios'] as List? ?? const [])
            .map((e) => '$e')
            .toList(),
        exemplos: (json['exemplos'] as List? ?? const [])
            .map((e) => '$e')
            .toList(),
        pesoMedioKg: (json['peso_medio_kg'] as num?)?.toDouble() ?? 0.5,
        faixaValores: FaixaValoresCatalogo.fromJson(
          (json['faixa_valores'] as Map<String, dynamic>?) ?? const {},
        ),
      );
}

class ModeloCatalogo {
  const ModeloCatalogo({
    required this.id,
    required this.nome,
    required this.marca,
    required this.categoria,
    required this.categoriaLabel,
    required this.subcategoria,
    required this.subcategoriaTitulo,
    required this.pesoMedioKg,
    required this.faixaValores,
  });

  final String id;
  final String nome;
  final String marca;
  final String categoria;
  final String categoriaLabel;
  final String subcategoria;
  final String subcategoriaTitulo;
  final double pesoMedioKg;
  final FaixaValoresCatalogo faixaValores;

  factory ModeloCatalogo.fromJson(Map<String, dynamic> json) => ModeloCatalogo(
    id: '${json['id'] ?? ''}',
    nome: '${json['nome'] ?? ''}',
    marca: '${json['marca'] ?? ''}',
    categoria: '${json['categoria'] ?? ''}',
    categoriaLabel: '${json['categoria_label'] ?? ''}',
    subcategoria: '${json['subcategoria'] ?? ''}',
    subcategoriaTitulo: '${json['subcategoria_titulo'] ?? ''}',
    pesoMedioKg: (json['peso_medio_kg'] as num?)?.toDouble() ?? 0.5,
    faixaValores: FaixaValoresCatalogo.fromJson(
      (json['faixa_valores'] as Map<String, dynamic>?) ?? const {},
    ),
  );
}

class CatalogoProdutosData {
  const CatalogoProdutosData({
    required this.avisoEstimativa,
    required this.estadosConservacao,
    required this.subcategorias,
    required this.modelos,
  });

  final String avisoEstimativa;
  final List<EstadoConservacaoCatalogo> estadosConservacao;
  final List<SubcategoriaCatalogo> subcategorias;
  final List<ModeloCatalogo> modelos;

  factory CatalogoProdutosData.fromJson(Map<String, dynamic> json) =>
      CatalogoProdutosData(
        avisoEstimativa: '${json['aviso_estimativa'] ?? ''}',
        estadosConservacao: (json['estados_conservacao'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(EstadoConservacaoCatalogo.fromJson)
            .toList(),
        subcategorias: (json['subcategorias'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SubcategoriaCatalogo.fromJson)
            .toList(),
        modelos: (json['modelos'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ModeloCatalogo.fromJson)
            .toList(),
      );
}

/// Seleção devolvida pelo guia de classificação para pré-preencher a Nova Solicitação.
class CatalogoSelecaoDispositivo {
  const CatalogoSelecaoDispositivo({
    required this.categoria,
    required this.subcategoria,
    this.nome,
    this.pesoMedioKg,
  });

  final String categoria;
  final String subcategoria;
  final String? nome;
  final double? pesoMedioKg;
}
