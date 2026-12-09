class CausaDoacaoData {
  const CausaDoacaoData({
    required this.codigo,
    required this.titulo,
    required this.organizacao,
    required this.descricao,
    required this.icone,
    required this.totalArrecadado,
    required this.totalDoacoes,
    required this.meuTotal,
  });

  final String codigo;
  final String titulo;
  final String organizacao;
  final String descricao;
  final String icone;
  final double totalArrecadado;
  final int totalDoacoes;
  final double meuTotal;

  factory CausaDoacaoData.fromJson(Map<String, dynamic> json) =>
      CausaDoacaoData(
        codigo: '${json['codigo'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        organizacao: '${json['organizacao'] ?? ''}',
        descricao: '${json['descricao'] ?? ''}',
        icone: '${json['icone'] ?? 'heart_handshake'}',
        totalArrecadado: (json['total_arrecadado'] as num?)?.toDouble() ?? 0,
        totalDoacoes: (json['total_doacoes'] as num?)?.toInt() ?? 0,
        meuTotal: (json['meu_total'] as num?)?.toDouble() ?? 0,
      );
}

class DoacaoData {
  const DoacaoData({
    required this.id,
    required this.protocolo,
    required this.causaCodigo,
    required this.causaTitulo,
    required this.organizacao,
    required this.valor,
    required this.ecopointsBonus,
    required this.origem,
    required this.status,
    required this.criadoEm,
    this.saqueId,
  });

  final String id;
  final String protocolo;
  final String causaCodigo;
  final String causaTitulo;
  final String organizacao;
  final double valor;
  final int ecopointsBonus;
  final String origem;
  final String status;
  final String criadoEm;
  final String? saqueId;

  factory DoacaoData.fromJson(Map<String, dynamic> json) => DoacaoData(
    id: '${json['id'] ?? ''}',
    protocolo: '${json['protocolo'] ?? json['id'] ?? ''}',
    causaCodigo: '${json['causa_codigo'] ?? ''}',
    causaTitulo: '${json['causa_titulo'] ?? ''}',
    organizacao: '${json['organizacao'] ?? ''}',
    valor: (json['valor'] as num?)?.toDouble() ?? 0,
    ecopointsBonus: (json['ecopoints_bonus'] as num?)?.toInt() ?? 0,
    origem: '${json['origem'] ?? 'carteira'}',
    status: '${json['status'] ?? 'confirmada'}',
    criadoEm: '${json['criado_em'] ?? ''}',
    saqueId: json['saque_id']?.toString(),
  );
}

class DoacaoResumoData {
  const DoacaoResumoData({
    required this.meuTotalDoado,
    required this.minhasDoacoes,
    required this.totalComunidade,
    required this.totalDoacoesComunidade,
  });

  final double meuTotalDoado;
  final int minhasDoacoes;
  final double totalComunidade;
  final int totalDoacoesComunidade;

  factory DoacaoResumoData.fromJson(Map<String, dynamic> json) =>
      DoacaoResumoData(
        meuTotalDoado: (json['meu_total_doado'] as num?)?.toDouble() ?? 0,
        minhasDoacoes: (json['minhas_doacoes'] as num?)?.toInt() ?? 0,
        totalComunidade: (json['total_comunidade'] as num?)?.toDouble() ?? 0,
        totalDoacoesComunidade:
            (json['total_doacoes_comunidade'] as num?)?.toInt() ?? 0,
      );
}

class PainelDoacoesData {
  const PainelDoacoesData({
    required this.saldoDisponivel,
    required this.valorMinimo,
    required this.regraBonus,
    required this.resumo,
    required this.causas,
    required this.historico,
  });

  final double saldoDisponivel;
  final double valorMinimo;
  final String regraBonus;
  final DoacaoResumoData resumo;
  final List<CausaDoacaoData> causas;
  final List<DoacaoData> historico;

  factory PainelDoacoesData.fromJson(Map<String, dynamic> json) =>
      PainelDoacoesData(
        saldoDisponivel: (json['saldo_disponivel'] as num?)?.toDouble() ?? 0,
        valorMinimo: (json['valor_minimo'] as num?)?.toDouble() ?? 1.0,
        regraBonus: '${json['regra_bonus'] ?? '+5 EcoPoints por R\$ 1,00'}',
        resumo: DoacaoResumoData.fromJson(
          (json['resumo'] as Map<String, dynamic>?) ?? const {},
        ),
        causas: (json['causas'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CausaDoacaoData.fromJson)
            .toList(),
        historico: (json['historico'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DoacaoData.fromJson)
            .toList(),
      );
}

class DoacaoResultadoData {
  const DoacaoResultadoData({
    required this.doacao,
    required this.mensagem,
    required this.painel,
    required this.repetido,
  });

  final DoacaoData doacao;
  final String mensagem;
  final PainelDoacoesData painel;
  final bool repetido;
}

/// Causas padrão disponíveis também no seletor rápido do Saque Pix.
const causasDoacaoPadrao = <(String, String)>[
  ('inclusao_digital', 'Inclusão Digital em Escolas'),
  ('reflorestamento', 'Reflorestamento Caatinga & Cerrado'),
  ('cooperativas_catadores', 'Cooperativas de Catadores'),
  ('educacao_ambiental', 'Educação Ambiental Comunitária'),
];
