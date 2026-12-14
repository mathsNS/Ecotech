class GamificacaoResumo {
  const GamificacaoResumo({
    required this.saldoEcopoints,
    required this.ecopointsAcumulados,
    required this.ecopointsGastos,
    required this.pesoTotalKg,
    required this.co2EvitadoKg,
    required this.totalDescartes,
    required this.missoesProntas,
  });

  final int saldoEcopoints;
  final int ecopointsAcumulados;
  final int ecopointsGastos;
  final double pesoTotalKg;
  final double co2EvitadoKg;
  final int totalDescartes;
  final int missoesProntas;

  factory GamificacaoResumo.fromJson(Map<String, dynamic> json) =>
      GamificacaoResumo(
        saldoEcopoints: (json['saldo_ecopoints'] as num?)?.toInt() ?? 0,
        ecopointsAcumulados:
            (json['ecopoints_acumulados'] as num?)?.toInt() ?? 0,
        ecopointsGastos: (json['ecopoints_gastos'] as num?)?.toInt() ?? 0,
        pesoTotalKg: (json['peso_total_kg'] as num?)?.toDouble() ?? 0,
        co2EvitadoKg: (json['co2_evitado_kg'] as num?)?.toDouble() ?? 0,
        totalDescartes: (json['total_descartes'] as num?)?.toInt() ?? 0,
        missoesProntas: (json['missoes_prontas'] as num?)?.toInt() ?? 0,
      );
}

class GamificacaoNivel {
  const GamificacaoNivel({
    required this.nome,
    required this.minimo,
    required this.multiplicador,
    required this.alcancado,
    required this.atual,
    this.alcancadoEm,
    this.pontosAoAlcancar,
  });

  final String nome;
  final int minimo;
  final double multiplicador;
  final bool alcancado;
  final bool atual;
  final String? alcancadoEm;
  final int? pontosAoAlcancar;

  factory GamificacaoNivel.fromJson(Map<String, dynamic> json) =>
      GamificacaoNivel(
        nome: '${json['nome'] ?? 'Bronze'}',
        minimo: (json['minimo'] as num?)?.toInt() ?? 0,
        multiplicador: (json['multiplicador'] as num?)?.toDouble() ?? 1.0,
        alcancado: json['alcancado'] == true,
        alcancadoEm: json['alcancado_em'] as String?,
        pontosAoAlcancar: (json['pontos_ao_alcancar'] as num?)?.toInt(),
        atual: json['atual'] == true,
      );
}

class GamificacaoTierInfo {
  const GamificacaoTierInfo({
    required this.nome,
    required this.multiplicador,
    required this.minimo,
    required this.proximoNome,
    required this.proximoMeta,
    required this.faltamPontos,
    required this.progressoPct,
    required this.niveis,
  });

  final String nome;
  final double multiplicador;
  final int minimo;
  final String? proximoNome;
  final int? proximoMeta;
  final int faltamPontos;
  final int progressoPct;
  final List<GamificacaoNivel> niveis;

  factory GamificacaoTierInfo.fromJson(Map<String, dynamic> json) =>
      GamificacaoTierInfo(
        nome: '${json['nome'] ?? 'Bronze'}',
        multiplicador: (json['multiplicador'] as num?)?.toDouble() ?? 1.0,
        minimo: (json['minimo'] as num?)?.toInt() ?? 0,
        proximoNome: json['proximo_nome']?.toString(),
        proximoMeta: (json['proximo_meta'] as num?)?.toInt(),
        faltamPontos: (json['faltam_pontos'] as num?)?.toInt() ?? 0,
        progressoPct: (json['progresso_pct'] as num?)?.toInt() ?? 0,
        niveis: (json['niveis'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoNivel.fromJson)
            .toList(),
      );
}

class GamificacaoDiaCheckin {
  const GamificacaoDiaCheckin({
    required this.dia,
    required this.pontosBase,
    required this.pontosTotal,
    required this.concluido,
    required this.atual,
  });

  final int dia;
  final int pontosBase;
  final int pontosTotal;
  final bool concluido;
  final bool atual;

  factory GamificacaoDiaCheckin.fromJson(Map<String, dynamic> json) =>
      GamificacaoDiaCheckin(
        dia: (json['dia'] as num?)?.toInt() ?? 1,
        pontosBase: (json['pontos_base'] as num?)?.toInt() ?? 10,
        pontosTotal: (json['pontos_total'] as num?)?.toInt() ?? 10,
        concluido: json['concluido'] == true,
        atual: json['atual'] == true,
      );
}

class GamificacaoCheckin {
  const GamificacaoCheckin({
    required this.jaFezHoje,
    required this.dataHoje,
    required this.streakAtual,
    required this.proximoDia,
    required this.recompensaHojeBase,
    required this.recompensaHojeTotal,
    required this.maiorStreak,
    required this.dias,
  });

  final bool jaFezHoje;
  final String dataHoje;
  final int streakAtual;
  final int proximoDia;
  final int recompensaHojeBase;
  final int recompensaHojeTotal;
  final int maiorStreak;
  final List<GamificacaoDiaCheckin> dias;

  factory GamificacaoCheckin.fromJson(Map<String, dynamic> json) =>
      GamificacaoCheckin(
        jaFezHoje: json['ja_fez_hoje'] == true,
        dataHoje: '${json['data_hoje'] ?? ''}',
        streakAtual: (json['streak_atual'] as num?)?.toInt() ?? 0,
        proximoDia: (json['proximo_dia'] as num?)?.toInt() ?? 1,
        recompensaHojeBase:
            (json['recompensa_hoje_base'] as num?)?.toInt() ?? 10,
        recompensaHojeTotal:
            (json['recompensa_hoje_total'] as num?)?.toInt() ?? 10,
        maiorStreak: (json['maior_streak'] as num?)?.toInt() ?? 0,
        dias: (json['dias'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoDiaCheckin.fromJson)
            .toList(),
      );
}

class GamificacaoMissao {
  const GamificacaoMissao({
    required this.codigo,
    required this.titulo,
    required this.descricao,
    required this.atual,
    required this.meta,
    required this.unidade,
    required this.progressoPct,
    required this.recompensaBase,
    required this.recompensaTotal,
    required this.status,
  });

  final String codigo;
  final String titulo;
  final String descricao;
  final num atual;
  final num meta;
  final String unidade;
  final int progressoPct;
  final int recompensaBase;
  final int recompensaTotal;
  final String status;

  bool get pronta => status == 'pronta_para_resgate';
  bool get resgatada => status == 'resgatada';

  factory GamificacaoMissao.fromJson(Map<String, dynamic> json) =>
      GamificacaoMissao(
        codigo: '${json['codigo'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        descricao: '${json['descricao'] ?? ''}',
        atual: (json['atual'] as num?) ?? 0,
        meta: (json['meta'] as num?) ?? 1,
        unidade: '${json['unidade'] ?? ''}',
        progressoPct: (json['progresso_pct'] as num?)?.toInt() ?? 0,
        recompensaBase: (json['recompensa_base'] as num?)?.toInt() ?? 0,
        recompensaTotal: (json['recompensa_total'] as num?)?.toInt() ?? 0,
        status: '${json['status'] ?? 'em_andamento'}',
      );
}

class GamificacaoConquista {
  const GamificacaoConquista({
    required this.codigo,
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.desbloqueada,
    required this.exclusiva,
  });

  final String codigo;
  final String titulo;
  final String descricao;
  final String icone;
  final bool desbloqueada;
  final bool exclusiva;

  factory GamificacaoConquista.fromJson(Map<String, dynamic> json) =>
      GamificacaoConquista(
        codigo: '${json['codigo'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        descricao: '${json['descricao'] ?? ''}',
        icone: '${json['icone'] ?? 'award'}',
        desbloqueada: json['desbloqueada'] == true,
        exclusiva: json['exclusiva'] == true,
      );
}

class GamificacaoRecompensa {
  const GamificacaoRecompensa({
    required this.codigo,
    required this.titulo,
    required this.descricao,
    required this.categoria,
    required this.custoEcopoints,
    required this.unica,
    required this.jaResgatadaUnica,
    required this.podeResgatar,
  });

  final String codigo;
  final String titulo;
  final String descricao;
  final String categoria;
  final int custoEcopoints;
  final bool unica;
  final bool jaResgatadaUnica;
  final bool podeResgatar;

  factory GamificacaoRecompensa.fromJson(Map<String, dynamic> json) =>
      GamificacaoRecompensa(
        codigo: '${json['codigo'] ?? ''}',
        titulo: '${json['titulo'] ?? ''}',
        descricao: '${json['descricao'] ?? ''}',
        categoria: '${json['categoria'] ?? 'cupom'}',
        custoEcopoints: (json['custo_ecopoints'] as num?)?.toInt() ?? 0,
        unica: json['unica'] == true,
        jaResgatadaUnica: json['ja_resgatada_unica'] == true,
        podeResgatar: json['pode_resgatar'] == true,
      );
}

class GamificacaoResgate {
  const GamificacaoResgate({
    required this.id,
    required this.recompensaCodigo,
    required this.recompensaTitulo,
    required this.categoria,
    required this.custoEcopoints,
    required this.codigoVoucher,
    required this.status,
    required this.criadoEm,
  });

  final String id;
  final String recompensaCodigo;
  final String recompensaTitulo;
  final String categoria;
  final int custoEcopoints;
  final String codigoVoucher;
  final String status;
  final String criadoEm;

  factory GamificacaoResgate.fromJson(Map<String, dynamic> json) =>
      GamificacaoResgate(
        id: '${json['id'] ?? ''}',
        recompensaCodigo: '${json['recompensa_codigo'] ?? ''}',
        recompensaTitulo: '${json['recompensa_titulo'] ?? ''}',
        categoria: '${json['categoria'] ?? ''}',
        custoEcopoints: (json['custo_ecopoints'] as num?)?.toInt() ?? 0,
        codigoVoucher: '${json['codigo_voucher'] ?? ''}',
        status: '${json['status'] ?? 'ativo'}',
        criadoEm: '${json['criado_em'] ?? ''}',
      );
}

class GamificacaoRankingItem {
  const GamificacaoRankingItem({
    required this.posicao,
    required this.nome,
    required this.tier,
    required this.pontosAcumulados,
    required this.pesoKg,
    required this.descartes,
    required this.ehVoce,
  });

  final int posicao;
  final String nome;
  final String tier;
  final int pontosAcumulados;
  final double pesoKg;
  final int descartes;
  final bool ehVoce;

  factory GamificacaoRankingItem.fromJson(Map<String, dynamic> json) =>
      GamificacaoRankingItem(
        posicao: (json['posicao'] as num?)?.toInt() ?? 0,
        nome: '${json['nome'] ?? ''}',
        tier: '${json['tier'] ?? 'Bronze'}',
        pontosAcumulados: (json['pontos_acumulados'] as num?)?.toInt() ?? 0,
        pesoKg: (json['peso_kg'] as num?)?.toDouble() ?? 0,
        descartes: (json['descartes'] as num?)?.toInt() ?? 0,
        ehVoce: json['eh_voce'] == true,
      );
}

class GamificacaoRanking {
  const GamificacaoRanking({
    required this.periodoLabel,
    required this.minhaPosicao,
    required this.totalParticipantes,
    required this.itens,
  });

  final String periodoLabel;
  final int? minhaPosicao;
  final int totalParticipantes;
  final List<GamificacaoRankingItem> itens;

  factory GamificacaoRanking.fromJson(Map<String, dynamic> json) =>
      GamificacaoRanking(
        periodoLabel: '${json['periodo_label'] ?? ''}',
        minhaPosicao: (json['minha_posicao'] as num?)?.toInt(),
        totalParticipantes:
            (json['total_participantes'] as num?)?.toInt() ?? 0,
        itens: (json['itens'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoRankingItem.fromJson)
            .toList(),
      );
}

class GamificacaoPainel {
  const GamificacaoPainel({
    required this.resumo,
    required this.tier,
    required this.checkin,
    required this.missoes,
    required this.conquistas,
    required this.recompensas,
    required this.resgates,
    required this.ranking,
  });

  final GamificacaoResumo resumo;
  final GamificacaoTierInfo tier;
  final GamificacaoCheckin checkin;
  final List<GamificacaoMissao> missoes;
  final List<GamificacaoConquista> conquistas;
  final List<GamificacaoRecompensa> recompensas;
  final List<GamificacaoResgate> resgates;
  final GamificacaoRanking ranking;

  factory GamificacaoPainel.fromJson(Map<String, dynamic> json) =>
      GamificacaoPainel(
        resumo: GamificacaoResumo.fromJson(
          (json['resumo'] as Map<String, dynamic>?) ?? const {},
        ),
        tier: GamificacaoTierInfo.fromJson(
          (json['tier'] as Map<String, dynamic>?) ?? const {},
        ),
        checkin: GamificacaoCheckin.fromJson(
          (json['checkin'] as Map<String, dynamic>?) ?? const {},
        ),
        missoes: (json['missoes'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoMissao.fromJson)
            .toList(),
        conquistas: (json['conquistas'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoConquista.fromJson)
            .toList(),
        recompensas: (json['recompensas'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoRecompensa.fromJson)
            .toList(),
        resgates: (json['resgates'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GamificacaoResgate.fromJson)
            .toList(),
        ranking: GamificacaoRanking.fromJson(
          (json['ranking'] as Map<String, dynamic>?) ?? const {},
        ),
      );
}

class GamificacaoAcaoResult {
  const GamificacaoAcaoResult({
    required this.mensagem,
    required this.painel,
    this.resgate,
  });

  final String mensagem;
  final GamificacaoPainel painel;
  final GamificacaoResgate? resgate;
}
