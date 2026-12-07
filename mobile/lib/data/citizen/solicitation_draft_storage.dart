import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Rascunho persistido localmente para a tela de Nova Solicitação.
class SolicitationDraft {
  const SolicitationDraft({
    required this.tipoColeta,
    this.pontoId,
    this.etapa = 0,
    this.tipoDispositivo = 'celular',
    this.subcategoria = 'smartphone_basico',
    this.nome = '',
    this.ano = 2020,
    this.quantidade = '1',
    this.pesoDesconhecido = true,
    this.peso = '',
    this.observacoes = '',
    this.cep = '',
    this.logradouro = '',
    this.numero = '',
    this.complemento = '',
    this.bairro = '',
    this.cidade = '',
    this.uf = '',
    this.referencia = '',
    this.contato = '',
    this.dataIso,
    this.horarioInicio,
    this.horarioFim,
  });

  final String tipoColeta;
  final String? pontoId;
  final int etapa;
  final String tipoDispositivo;
  final String subcategoria;
  final String nome;
  final int ano;
  final String quantidade;
  final bool pesoDesconhecido;
  final String peso;
  final String observacoes;
  final String cep;
  final String logradouro;
  final String numero;
  final String complemento;
  final String bairro;
  final String cidade;
  final String uf;
  final String referencia;
  final String contato;
  final String? dataIso;
  final String? horarioInicio;
  final String? horarioFim;

  bool get temConteudoUtil =>
      nome.trim().isNotEmpty ||
      observacoes.trim().isNotEmpty ||
      peso.trim().isNotEmpty ||
      cep.trim().isNotEmpty ||
      logradouro.trim().isNotEmpty ||
      contato.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'tipo_coleta': tipoColeta,
    'ponto_id': pontoId,
    'etapa': etapa,
    'tipo_dispositivo': tipoDispositivo,
    'subcategoria': subcategoria,
    'nome': nome,
    'ano': ano,
    'quantidade': quantidade,
    'peso_desconhecido': pesoDesconhecido,
    'peso': peso,
    'observacoes': observacoes,
    'cep': cep,
    'logradouro': logradouro,
    'numero': numero,
    'complemento': complemento,
    'bairro': bairro,
    'cidade': cidade,
    'uf': uf,
    'referencia': referencia,
    'contato': contato,
    'data_iso': dataIso,
    'horario_inicio': horarioInicio,
    'horario_fim': horarioFim,
  };

  factory SolicitationDraft.fromJson(Map<String, dynamic> json) =>
      SolicitationDraft(
        tipoColeta: (json['tipo_coleta'] as String?) ?? 'domiciliar',
        pontoId: json['ponto_id'] as String?,
        etapa: (json['etapa'] as num?)?.toInt() ?? 0,
        tipoDispositivo: (json['tipo_dispositivo'] as String?) ?? 'celular',
        subcategoria:
            (json['subcategoria'] as String?) ?? 'smartphone_basico',
        nome: (json['nome'] as String?) ?? '',
        ano: (json['ano'] as num?)?.toInt() ?? 2020,
        quantidade: (json['quantidade'] as String?) ?? '1',
        pesoDesconhecido: (json['peso_desconhecido'] as bool?) ?? true,
        peso: (json['peso'] as String?) ?? '',
        observacoes: (json['observacoes'] as String?) ?? '',
        cep: (json['cep'] as String?) ?? '',
        logradouro: (json['logradouro'] as String?) ?? '',
        numero: (json['numero'] as String?) ?? '',
        complemento: (json['complemento'] as String?) ?? '',
        bairro: (json['bairro'] as String?) ?? '',
        cidade: (json['cidade'] as String?) ?? '',
        uf: (json['uf'] as String?) ?? '',
        referencia: (json['referencia'] as String?) ?? '',
        contato: (json['contato'] as String?) ?? '',
        dataIso: json['data_iso'] as String?,
        horarioInicio: json['horario_inicio'] as String?,
        horarioFim: json['horario_fim'] as String?,
      );
}

/// Armazena e recupera o rascunho da solicitação localmente.
class SolicitationDraftStorage {
  SolicitationDraftStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ecotech_nova_solicitacao_rascunho_v1';
  final FlutterSecureStorage _storage;
  SolicitationDraft? _memoria;

  Future<SolicitationDraft?> carregar() async {
    if (_memoria != null) return _memoria;
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      _memoria = SolicitationDraft.fromJson(decoded);
      return _memoria;
    } catch (_) {
      return _memoria;
    }
  }

  Future<void> salvar(SolicitationDraft draft) async {
    _memoria = draft;
    try {
      await _storage.write(key: _key, value: jsonEncode(draft.toJson()));
    } catch (_) {
      // Mantém em memória caso storage nativo não esteja disponível (ex.: testes).
    }
  }

  Future<void> limpar() async {
    _memoria = null;
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Ignora erro de plataforma em ambiente de teste.
    }
  }
}

final solicitationDraftStorageProvider = Provider<SolicitationDraftStorage>(
  (ref) => SolicitationDraftStorage(),
);
