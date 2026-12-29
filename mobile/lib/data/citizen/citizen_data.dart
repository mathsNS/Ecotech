import '../../core/utils/schedule_validator.dart';

double _double(dynamic value) => (value as num?)?.toDouble() ?? 0;
int _int(dynamic value) => (value as num?)?.toInt() ?? 0;

class PontoColetaData {
  const PontoColetaData({
    required this.id,
    required this.nome,
    required this.empresa,
    required this.endereco,
    required this.capacidadeKg,
    required this.ocupacaoKg,
    required this.disponibilidadePercentual,
    this.latitude,
    this.longitude,
    this.horarioFuncionamento = const [],
    this.horarioResumo = 'Seg–Sex 08:00–18:00 · Sáb 08:00–12:00',
    this.categoriasAceitas = const ['*'],
    this.abertoAgora = true,
    this.statusFuncionamento = 'aberto',
    this.statusTexto = '',
    this.proximoHorario,
    this.distanciaKm,
    this.planoEmpresa = 'free',
    this.destaqueBusca = false,
    this.destaqueAtivo = false,
    this.destaqueNivel = 0,
    this.destaqueSelo,
    this.notaMedia = 0,
    this.totalAvaliacoes = 0,
  });

  factory PontoColetaData.fromJson(Map<String, dynamic> json) =>
      PontoColetaData(
        id: json['id'] as String,
        nome: json['nome'] as String? ?? '',
        empresa: json['empresa'] as String? ?? '',
        endereco: json['endereco'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        capacidadeKg: _double(json['capacidade_kg']),
        ocupacaoKg: _double(json['ocupacao_kg']),
        disponibilidadePercentual: _double(json['disponibilidade_percentual']),
        horarioFuncionamento: (json['horario_funcionamento'] as List? ?? const [])
            .map(
              (item) => JanelaFuncionamento.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
        horarioResumo:
            json['horario_resumo'] as String? ??
            'Seg–Sex 08:00–18:00 · Sáb 08:00–12:00',
        categoriasAceitas: (json['categorias_aceitas'] as List? ?? const ['*'])
            .map((e) => e.toString())
            .toList(),
        abertoAgora: json['aberto_agora'] == null
            ? true
            : json['aberto_agora'] == true,
        statusFuncionamento:
            json['status_funcionamento'] as String? ??
            (json['aberto_agora'] == false ? 'fechado' : 'aberto'),
        statusTexto: json['status_texto'] as String? ?? '',
        proximoHorario: json['proximo_horario'] as String?,
        distanciaKm: (json['distancia_km'] as num?)?.toDouble(),
        planoEmpresa: json['plano_empresa'] as String? ?? 'free',
        destaqueBusca: json['destaque_busca'] == true,
        destaqueAtivo: json['destaque_ativo'] == true,
        destaqueNivel: _int(json['destaque_nivel']),
        destaqueSelo: json['destaque_selo'] as String?,
        notaMedia: _double(json['nota_media']),
        totalAvaliacoes: _int(json['total_avaliacoes']),
      );

  final String id;
  final String nome;
  final String empresa;
  final String endereco;
  final double? latitude;
  final double? longitude;
  final double capacidadeKg;
  final double ocupacaoKg;
  final double disponibilidadePercentual;
  final List<JanelaFuncionamento> horarioFuncionamento;
  final String horarioResumo;
  final List<String> categoriasAceitas;
  final bool abertoAgora;
  final String statusFuncionamento;
  final String statusTexto;
  final String? proximoHorario;
  final double? distanciaKm;
  final String planoEmpresa;
  final bool destaqueBusca;
  final bool destaqueAtivo;
  final int destaqueNivel;
  final String? destaqueSelo;
  final double notaMedia;
  final int totalAvaliacoes;

  bool get temCoordenadas => latitude != null && longitude != null;
  bool get fechadoAgora => !abertoAgora || statusFuncionamento == 'fechado';

  bool get aceitaEntrega =>
      capacidadeKg > 0 &&
      ocupacaoKg < capacidadeKg &&
      disponibilidadePercentual > 0;

  PontoColetaData copyWithDistancia(double? km) => PontoColetaData(
    id: id,
    nome: nome,
    empresa: empresa,
    endereco: endereco,
    latitude: latitude,
    longitude: longitude,
    capacidadeKg: capacidadeKg,
    ocupacaoKg: ocupacaoKg,
    disponibilidadePercentual: disponibilidadePercentual,
    horarioFuncionamento: horarioFuncionamento,
    horarioResumo: horarioResumo,
    categoriasAceitas: categoriasAceitas,
    abertoAgora: abertoAgora,
    statusFuncionamento: statusFuncionamento,
    statusTexto: statusTexto,
    proximoHorario: proximoHorario,
    distanciaKm: km,
    planoEmpresa: planoEmpresa,
    destaqueBusca: destaqueBusca,
    destaqueAtivo: destaqueAtivo,
    destaqueNivel: destaqueNivel,
    destaqueSelo: destaqueSelo,
    notaMedia: notaMedia,
    totalAvaliacoes: totalAvaliacoes,
  );
}

class SolicitacaoData {
  const SolicitacaoData({
    required this.id,
    required this.estado,
    required this.pesoEstimadoKg,
    required this.pesoConfirmadoKg,
    required this.pesoOrigem,
    required this.quantidadeItens,
    this.empresa,
    this.pontoColeta,
    this.tipoColeta,
    this.dataCriacao,
  });

  factory SolicitacaoData.fromJson(Map<String, dynamic> json) =>
      SolicitacaoData(
        id: json['id'] as String,
        estado: json['estado'] as String? ?? '',
        pesoEstimadoKg: _double(json['peso_estimado_kg']),
        pesoConfirmadoKg: json['peso_confirmado_kg'] == null
            ? null
            : _double(json['peso_confirmado_kg']),
        pesoOrigem: json['peso_origem'] as String? ?? 'estimado',
        quantidadeItens: _int(json['quantidade_itens']),
        empresa: json['empresa'] as String?,
        pontoColeta: json['ponto_coleta'] as String?,
        tipoColeta: json['tipo_coleta'] as String?,
        dataCriacao: DateTime.tryParse(json['data_criacao'] as String? ?? ''),
      );

  final String id;
  final String estado;
  final double pesoEstimadoKg;
  final double? pesoConfirmadoKg;
  final String pesoOrigem;
  final int quantidadeItens;
  final String? empresa;
  final String? pontoColeta;
  final String? tipoColeta;
  final DateTime? dataCriacao;

  double get pesoExibidoKg => pesoConfirmadoKg ?? pesoEstimadoKg;
}

class SolicitacoesPagina {
  const SolicitacoesPagina({
    required this.itens,
    required this.pagina,
    required this.totalPaginas,
    required this.total,
    this.estatisticas = const {},
  });

  factory SolicitacoesPagina.fromJson(Map<String, dynamic> json) =>
      SolicitacoesPagina(
        itens: (json['itens'] as List? ?? const [])
            .map(
              (item) => SolicitacaoData.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
        pagina: _int(json['pagina']),
        totalPaginas: _int(json['total_paginas']),
        total: _int(json['total']),
        estatisticas: Map<String, dynamic>.from(
          json['estatisticas'] as Map? ?? const {},
        ).map((key, value) => MapEntry(key, _int(value))),
      );

  final List<SolicitacaoData> itens;
  final int pagina;
  final int totalPaginas;
  final int total;
  final Map<String, int> estatisticas;
}

class ItemSolicitacaoData {
  const ItemSolicitacaoData({
    required this.nome,
    required this.tipo,
    required this.subcategoria,
    required this.quantidade,
    required this.pesoUnitarioKg,
    this.modelo,
    this.anoFabricacao,
    this.observacoes,
  });

  factory ItemSolicitacaoData.fromJson(Map<String, dynamic> json) =>
      ItemSolicitacaoData(
        nome: json['nome'] as String? ?? '',
        tipo: json['tipo'] as String? ?? '',
        subcategoria: json['subcategoria'] as String? ?? '',
        quantidade: _int(json['quantidade']),
        pesoUnitarioKg: _double(json['peso_kg']),
        modelo: json['modelo'] as String?,
        anoFabricacao: (json['ano_fabricacao'] as num?)?.toInt(),
        observacoes: json['observacoes'] as String?,
      );

  final String nome;
  final String tipo;
  final String subcategoria;
  final int quantidade;
  final double pesoUnitarioKg;
  final String? modelo;
  final int? anoFabricacao;
  final String? observacoes;
}

class FotoSolicitacaoData {
  const FotoSolicitacaoData({
    required this.id,
    required this.nome,
    required this.url,
  });

  factory FotoSolicitacaoData.fromJson(Map<String, dynamic> json) =>
      FotoSolicitacaoData(
        id: json['id'] as String,
        nome: json['nome_arquivo'] as String? ?? 'Foto do produto',
        url: json['url'] as String,
      );

  final String id;
  final String nome;
  final String url;
}

class HistoricoSolicitacaoData {
  const HistoricoSolicitacaoData(this.mensagem, this.timestamp);

  factory HistoricoSolicitacaoData.fromJson(Map<String, dynamic> json) =>
      HistoricoSolicitacaoData(
        json['mensagem'] as String? ?? '',
        json['timestamp'] as String? ?? '',
      );

  final String mensagem;
  final String timestamp;
}

class SolicitacaoDetalhesData extends SolicitacaoData {
  const SolicitacaoDetalhesData({
    required super.id,
    required super.estado,
    required super.pesoEstimadoKg,
    required super.pesoConfirmadoKg,
    required super.pesoOrigem,
    required super.quantidadeItens,
    required this.pesoInformadoCidadao,
    required this.itens,
    required this.fotos,
    required this.historico,
    super.empresa,
    super.pontoColeta,
    super.tipoColeta,
    super.dataCriacao,
    this.enderecoColeta,
    this.nomeContato,
    this.dataAgendamento,
    this.metodoTratamento,
    this.pesoConfirmadoEm,
    this.agendamento,
    this.avaliacao,
    this.motivoCancelamento,
    this.noshowCount = 0,
    this.redespachosCount = 0,
    this.podeCancelar = false,
    this.podeRegistrarNoShow = false,
    this.statusPeso = 'estimado',
    this.podeResponderPeso = false,
    this.emDisputaPeso = false,
    this.pesoContestacaoMotivo,
    this.confirmadoCidadao = false,
    this.podeGerarQr = false,
    this.avaliacaoEmpresa,
    this.podeAvaliarEmpresa = false,
  });

  factory SolicitacaoDetalhesData.fromJson(Map<String, dynamic> json) {
    final base = SolicitacaoData.fromJson(json);
    final acoes = Map<String, dynamic>.from(json['acoes'] as Map? ?? const {});
    List<T> lista<T>(String key, T Function(Map<String, dynamic>) parse) =>
        (json[key] as List? ?? const [])
            .map((item) => parse(Map<String, dynamic>.from(item as Map)))
            .toList();
    return SolicitacaoDetalhesData(
      id: base.id,
      estado: base.estado,
      pesoEstimadoKg: base.pesoEstimadoKg,
      pesoConfirmadoKg: base.pesoConfirmadoKg,
      pesoOrigem: base.pesoOrigem,
      quantidadeItens: base.quantidadeItens,
      empresa: base.empresa,
      pontoColeta: base.pontoColeta,
      tipoColeta: base.tipoColeta,
      dataCriacao: base.dataCriacao,
      pesoInformadoCidadao: json['peso_informado_cidadao'] == true,
      enderecoColeta: json['endereco_coleta'] as String?,
      nomeContato: json['nome_contato'] as String?,
      dataAgendamento: json['data_agendamento'] as String?,
      metodoTratamento: json['metodo_tratamento'] as String?,
      pesoConfirmadoEm: json['peso_confirmado_em'] as String?,
      itens: lista('itens', ItemSolicitacaoData.fromJson),
      fotos: lista('fotos', FotoSolicitacaoData.fromJson),
      historico: lista('historico', HistoricoSolicitacaoData.fromJson),
      agendamento: json['agendamento'] == null
          ? null
          : Map<String, dynamic>.from(json['agendamento'] as Map),
      avaliacao: json['avaliacao'] == null
          ? null
          : Map<String, dynamic>.from(json['avaliacao'] as Map),
      motivoCancelamento: json['motivo_cancelamento'] as String?,
      noshowCount: _int(json['noshow_count']),
      redespachosCount: _int(json['redespachos_count']),
      podeCancelar: acoes['pode_cancelar'] == true,
      podeRegistrarNoShow: acoes['pode_registrar_noshow'] == true,
      statusPeso: json['status_peso'] as String? ?? 'estimado',
      podeResponderPeso: acoes['pode_responder_peso'] == true,
      emDisputaPeso: acoes['em_disputa_peso'] == true,
      pesoContestacaoMotivo: json['peso_contestacao_motivo'] as String?,
      confirmadoCidadao: json['confirmado_cidadao'] == true,
      podeGerarQr: acoes['pode_gerar_qr'] == true,
      avaliacaoEmpresa: json['avaliacao_empresa'] == null
          ? null
          : AvaliacaoEmpresaData.fromJson(
              Map<String, dynamic>.from(json['avaliacao_empresa'] as Map),
            ),
      podeAvaliarEmpresa: json['pode_avaliar_empresa'] == true,
    );
  }

  final bool pesoInformadoCidadao;
  final String? enderecoColeta;
  final String? nomeContato;
  final String? dataAgendamento;
  final String? metodoTratamento;
  final String? pesoConfirmadoEm;
  final List<ItemSolicitacaoData> itens;
  final List<FotoSolicitacaoData> fotos;
  final List<HistoricoSolicitacaoData> historico;
  final Map<String, dynamic>? agendamento;
  final Map<String, dynamic>? avaliacao;
  final String? motivoCancelamento;
  final int noshowCount;
  final int redespachosCount;
  final bool podeCancelar;
  final bool podeRegistrarNoShow;
  final String statusPeso;
  final bool podeResponderPeso;
  final bool emDisputaPeso;
  final String? pesoContestacaoMotivo;
  final bool confirmadoCidadao;
  final bool podeGerarQr;
  final AvaliacaoEmpresaData? avaliacaoEmpresa;
  final bool podeAvaliarEmpresa;
}

class AvaliacaoEmpresaData {
  const AvaliacaoEmpresaData({
    required this.id,
    required this.tipoColeta,
    required this.nota,
    this.criterios = const {},
    this.comentario = '',
    this.criadoEm = '',
  });

  factory AvaliacaoEmpresaData.fromJson(Map<String, dynamic> json) =>
      AvaliacaoEmpresaData(
        id: json['id'] as String? ?? '',
        tipoColeta: json['tipo_coleta'] as String? ?? 'domiciliar',
        nota: _int(json['nota']),
        criterios: (json['criterios'] as Map? ?? const {}).map(
          (k, v) => MapEntry(k.toString(), _int(v)),
        ),
        comentario: json['comentario'] as String? ?? '',
        criadoEm: json['criado_em'] as String? ?? '',
      );

  final String id;
  final String tipoColeta;
  final int nota;
  final Map<String, int> criterios;
  final String comentario;
  final String criadoEm;
}

class ComprovanteEntregaData {
  const ComprovanteEntregaData({
    required this.solicitacaoId,
    required this.tokenQr,
    required this.codigoContingencia,
    this.validoDe,
    this.validoAte,
    this.confirmadoCidadao = false,
    this.confirmadoEmpresa = false,
  });

  factory ComprovanteEntregaData.fromJson(Map<String, dynamic> json) =>
      ComprovanteEntregaData(
        solicitacaoId: json['solicitacao_id'] as String? ?? '',
        tokenQr: json['token_qr'] as String? ?? '',
        codigoContingencia: json['codigo_contingencia'] as String? ?? '',
        validoDe: json['valido_de'] as String?,
        validoAte: json['valido_ate'] as String?,
        confirmadoCidadao: json['confirmado_cidadao'] == true,
        confirmadoEmpresa: json['confirmado_empresa'] == true,
      );

  final String solicitacaoId;
  final String tokenQr;
  final String codigoContingencia;
  final String? validoDe;
  final String? validoAte;
  final bool confirmadoCidadao;
  final bool confirmadoEmpresa;
}

class EntregaData {
  const EntregaData({
    required this.id,
    required this.valor,
    required this.empresa,
    required this.data,
    required this.hora,
    required this.status,
    this.solicitacaoId,
  });

  factory EntregaData.fromJson(Map<String, dynamic> json) => EntregaData(
    id: json['id'] as String,
    valor: _double(json['valor']),
    empresa: json['empresa'] as String? ?? '',
    data: json['data'] as String? ?? '',
    hora: json['hora'] as String? ?? '',
    status: json['status'] as String? ?? '',
    solicitacaoId: json['id_solicitacao'] as String?,
  );

  final String id;
  final double valor;
  final String empresa;
  final String data;
  final String hora;
  final String status;
  final String? solicitacaoId;
}

class EnderecoCepData {
  const EnderecoCepData({
    required this.cep,
    required this.logradouro,
    required this.bairro,
    required this.cidade,
    required this.uf,
    this.latitude,
    this.longitude,
  });

  factory EnderecoCepData.fromJson(Map<String, dynamic> json) =>
      EnderecoCepData(
        cep: json['cep'] as String? ?? '',
        logradouro: json['logradouro'] as String? ?? '',
        bairro: json['bairro'] as String? ?? '',
        cidade: json['cidade'] as String? ?? '',
        uf: json['uf'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
      );

  final String cep;
  final String logradouro;
  final String bairro;
  final String cidade;
  final String uf;
  final double? latitude;
  final double? longitude;
}
