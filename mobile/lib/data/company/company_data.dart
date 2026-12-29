import '../../core/utils/schedule_validator.dart';

double _double(dynamic value) => (value as num?)?.toDouble() ?? 0;

class EntregaPontoData {
  const EntregaPontoData({
    required this.id,
    required this.cidadao,
    required this.estado,
    required this.pesoKg,
    required this.pesoInformadoCidadao,
    required this.confirmadoEmpresa,
    required this.podeConfirmar,
    this.dataAgendamento,
    this.pesoConfirmadoKg,
  });

  factory EntregaPontoData.fromJson(Map<String, dynamic> json) =>
      EntregaPontoData(
        id: json['id'] as String,
        cidadao: json['cidadao'] as String? ?? '',
        estado: json['estado'] as String? ?? '',
        pesoKg: _double(json['peso_kg']),
        pesoInformadoCidadao: json['peso_informado_cidadao'] == true,
        confirmadoEmpresa: json['confirmado_empresa'] == true,
        podeConfirmar: json['pode_confirmar'] == true,
        dataAgendamento: json['data_agendamento'] as String?,
        pesoConfirmadoKg: json['peso_confirmado_kg'] == null
            ? null
            : _double(json['peso_confirmado_kg']),
      );

  final String id;
  final String cidadao;
  final String estado;
  final double pesoKg;
  final bool pesoInformadoCidadao;
  final bool confirmadoEmpresa;
  final bool podeConfirmar;
  final String? dataAgendamento;
  final double? pesoConfirmadoKg;
}

class PontoEmpresaData {
  const PontoEmpresaData({
    required this.id,
    required this.nome,
    required this.endereco,
    required this.capacidadeKg,
    required this.ocupacaoKg,
    required this.ativa,
    required this.solicitacoes,
    this.horarioFuncionamento = const [],
    this.horarioResumo = 'Seg–Sex 08:00–18:00 · Sáb 08:00–12:00',
    this.categoriasAceitas = const ['*'],
    this.planoEmpresa = 'free',
    this.permiteDestaque = false,
    this.destaqueBusca = false,
    this.destaqueAtivo = false,
    this.destaqueNivel = 0,
    this.destaqueSelo,
    this.abertoAgora = true,
    this.statusTexto = '',
  });

  factory PontoEmpresaData.fromJson(Map<String, dynamic> json) =>
      PontoEmpresaData(
        id: json['id'] as String,
        nome: json['nome'] as String? ?? '',
        endereco: json['endereco'] as String? ?? '',
        capacidadeKg: _double(json['capacidade_kg']),
        ocupacaoKg: _double(json['ocupacao_kg']),
        ativa: json['ativa'] == true,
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
        planoEmpresa: json['plano_empresa'] as String? ?? 'free',
        permiteDestaque: json['permite_destaque'] == true,
        destaqueBusca: json['destaque_busca'] == true,
        destaqueAtivo: json['destaque_ativo'] == true,
        destaqueNivel: (json['destaque_nivel'] as num?)?.toInt() ?? 0,
        destaqueSelo: json['destaque_selo'] as String?,
        abertoAgora: json['aberto_agora'] == null
            ? true
            : json['aberto_agora'] == true,
        statusTexto: json['status_texto'] as String? ?? '',
        solicitacoes: (json['solicitacoes'] as List? ?? const [])
            .map(
              (item) => EntregaPontoData.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
      );

  final String id;
  final String nome;
  final String endereco;
  final double capacidadeKg;
  final double ocupacaoKg;
  final bool ativa;
  final List<JanelaFuncionamento> horarioFuncionamento;
  final String horarioResumo;
  final List<String> categoriasAceitas;
  final String planoEmpresa;
  final bool permiteDestaque;
  final bool destaqueBusca;
  final bool destaqueAtivo;
  final int destaqueNivel;
  final String? destaqueSelo;
  final bool abertoAgora;
  final String statusTexto;
  final List<EntregaPontoData> solicitacoes;

  double get ocupacaoPercentual => capacidadeKg <= 0
      ? 0
      : (ocupacaoKg / capacidadeKg).clamp(0, 1).toDouble();
}

class BaseEmpresaData {
  const BaseEmpresaData({
    required this.id,
    required this.nome,
    required this.endereco,
    required this.raioAtendimentoKm,
    this.raioColetaDomiciliarKm,
    required this.capacidadeKg,
    required this.ocupacaoKg,
    required this.capacidadeDisponivelKg,
    required this.realizaColetaDomiciliar,
    required this.ativa,
    this.pontoColetaId,
    this.categoriasAtendidas = const ['*'],
    this.disponibilidade = const [],
    this.indisponivelAte,
  });

  factory BaseEmpresaData.fromJson(Map<String, dynamic> json) =>
      BaseEmpresaData(
        id: json['id'] as String,
        nome: json['nome'] as String? ?? '',
        endereco: json['endereco'] as String? ?? '',
        raioAtendimentoKm: _double(json['raio_atendimento_km']),
        raioColetaDomiciliarKm: json['raio_coleta_domiciliar_km'] == null
            ? null
            : _double(json['raio_coleta_domiciliar_km']),
        capacidadeKg: _double(json['capacidade_kg']),
        ocupacaoKg: _double(json['ocupacao_kg']),
        capacidadeDisponivelKg: _double(json['capacidade_disponivel_kg']),
        realizaColetaDomiciliar: json['realiza_coleta_domiciliar'] == true,
        ativa: json['ativa'] == true,
        pontoColetaId: json['ponto_coleta_id'] as String?,
        categoriasAtendidas:
            (json['categorias_atendidas'] as List? ?? const ['*'])
                .map((e) => e.toString())
                .toList(),
        disponibilidade: (json['disponibilidade'] as List? ?? const [])
            .map(
              (item) => JanelaFuncionamento.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
        indisponivelAte: json['indisponivel_ate'] as String?,
      );

  final String id;
  final String nome;
  final String endereco;
  final double raioAtendimentoKm;
  final double? raioColetaDomiciliarKm;
  final double capacidadeKg;
  final double ocupacaoKg;
  final double capacidadeDisponivelKg;
  final bool realizaColetaDomiciliar;
  final bool ativa;
  final String? pontoColetaId;
  final List<String> categoriasAtendidas;
  final List<JanelaFuncionamento> disponibilidade;
  final String? indisponivelAte;
}

class OportunidadeData {
  const OportunidadeData({
    required this.id,
    required this.solicitacaoId,
    required this.baseId,
    required this.baseNome,
    required this.distanciaKm,
    required this.expiraEm,
    required this.categorias,
    required this.pesoEstimadoKg,
    required this.agendadaPara,
    this.classePreco = '',
    this.pisoMinimoReais = 0,
    this.taxaFixaReais = 0,
  });

  factory OportunidadeData.fromJson(Map<String, dynamic> json) {
    final dados = Map<String, dynamic>.from(json['dados'] as Map? ?? const {});
    return OportunidadeData(
      id: json['id'] as String,
      solicitacaoId: json['solicitacao_id'] as String,
      baseId: json['base_operacional_id'] as String,
      baseNome: json['base_nome'] as String? ?? '',
      distanciaKm: _double(json['distancia_km']),
      expiraEm: json['expira_em'] as String? ?? '',
      categorias: (dados['categorias'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      pesoEstimadoKg: _double(dados['peso_estimado_kg']),
      agendadaPara: dados['agendada_para'] as String? ?? '',
      classePreco: json['classe_preco'] as String? ?? '',
      pisoMinimoReais: _double(json['piso_minimo_reais']),
      taxaFixaReais: _double(json['taxa_fixa_reais']),
    );
  }

  final String id;
  final String solicitacaoId;
  final String baseId;
  final String baseNome;
  final double distanciaKm;
  final String expiraEm;
  final List<String> categorias;
  final double pesoEstimadoKg;
  final String agendadaPara;
  final String classePreco;
  final double pisoMinimoReais;
  final double taxaFixaReais;
}

class AceiteOportunidadeData {
  const AceiteOportunidadeData({
    required this.solicitacaoId,
    required this.endereco,
    required this.nomeContato,
    required this.dataAgendamento,
    this.valorPropostoReais,
  });

  factory AceiteOportunidadeData.fromJson(Map<String, dynamic> json) {
    final proposta = json['proposta'] as Map?;
    return AceiteOportunidadeData(
      solicitacaoId: json['solicitacao_id'] as String,
      endereco: json['endereco_coleta'] as String? ?? '',
      nomeContato: json['nome_contato'] as String? ?? '',
      dataAgendamento: json['data_agendamento'] as String? ?? '',
      valorPropostoReais: proposta == null
          ? null
          : _double(proposta['valor_proposto_reais']),
    );
  }

  final String solicitacaoId;
  final String endereco;
  final String nomeContato;
  final String dataAgendamento;
  final double? valorPropostoReais;
}

class CadastroOperacionalData {
  const CadastroOperacionalData({
    required this.pronto,
    required this.status,
    required this.licencaVencida,
    required this.pendencias,
    this.responsavelTecnico = '',
    this.cargoResponsavel = '',
    this.telefoneOperacional = '',
    this.licencaAmbientalNumero = '',
    this.licencaAmbientalValidade,
    this.frota = const [],
    this.motoristas = const [],
    this.destinadorNome = '',
    this.destinadorCnpj = '',
    this.destinadorLicenca = '',
    this.homologadoAdmin = false,
  });

  factory CadastroOperacionalData.fromJson(Map<String, dynamic> json) {
    final cad = Map<String, dynamic>.from(
      json['cadastro'] as Map? ?? const {},
    );
    return CadastroOperacionalData(
      pronto: json['pronto'] == true,
      status: json['status'] as String? ?? 'rascunho',
      licencaVencida: json['licenca_vencida'] == true,
      pendencias: (json['pendencias'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      responsavelTecnico: cad['responsavel_tecnico'] as String? ?? '',
      cargoResponsavel: cad['cargo_responsavel'] as String? ?? '',
      telefoneOperacional: cad['telefone_operacional'] as String? ?? '',
      licencaAmbientalNumero: cad['licenca_ambiental_numero'] as String? ?? '',
      licencaAmbientalValidade: cad['licenca_ambiental_validade'] as String?,
      frota: (cad['frota'] as List? ?? const [])
          .map((e) => Map<String, String>.from(
                (e as Map).map((k, v) => MapEntry(k.toString(), (v ?? '').toString())),
              ))
          .toList(),
      motoristas: (cad['motoristas'] as List? ?? const [])
          .map((e) => Map<String, String>.from(
                (e as Map).map((k, v) => MapEntry(k.toString(), (v ?? '').toString())),
              ))
          .toList(),
      destinadorNome: cad['destinador_nome'] as String? ?? '',
      destinadorCnpj: cad['destinador_cnpj'] as String? ?? '',
      destinadorLicenca: cad['destinador_licenca'] as String? ?? '',
      homologadoAdmin: cad['homologado_admin'] == true,
    );
  }

  final bool pronto;
  final String status;
  final bool licencaVencida;
  final List<String> pendencias;
  final String responsavelTecnico;
  final String cargoResponsavel;
  final String telefoneOperacional;
  final String licencaAmbientalNumero;
  final String? licencaAmbientalValidade;
  final List<Map<String, String>> frota;
  final List<Map<String, String>> motoristas;
  final String destinadorNome;
  final String destinadorCnpj;
  final String destinadorLicenca;
  final bool homologadoAdmin;
}
