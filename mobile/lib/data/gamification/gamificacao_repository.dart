import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/api_providers.dart';
import 'gamificacao_data.dart';

final gamificacaoRepositoryProvider = Provider<GamificacaoRepository>(
  (ref) => GamificacaoRepository(ref.watch(apiClientProvider)),
);

class GamificacaoRepository {
  GamificacaoRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final resp = await _api.dio.request<dynamic>(
        path,
        data: data,
        options: Options(method: method),
      );
      if (resp.data is Map<String, dynamic>) {
        return resp.data as Map<String, dynamic>;
      }
      if (resp.data is Map) {
        return Map<String, dynamic>.from(resp.data as Map);
      }
      throw ApiException('Resposta inesperada do servidor.');
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['erro'] != null) {
        throw ApiException(data['erro'].toString());
      }
      throw ApiException(
        'Não foi possível se comunicar com o servidor. Tente novamente.',
      );
    }
  }

  Future<GamificacaoPainel> obterPainel() async {
    final json = await _json('GET', '/api/v1/gamificacao');
    return GamificacaoPainel.fromJson(json);
  }

  Future<GamificacaoAcaoResult> fazerCheckin() async {
    final json = await _json('POST', '/api/v1/gamificacao/checkin');
    return GamificacaoAcaoResult(
      mensagem: '${json['mensagem'] ?? 'Check-in realizado!'}',
      painel: GamificacaoPainel.fromJson(
        (json['painel'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<GamificacaoAcaoResult> resgatarMissao(String codigo) async {
    final json = await _json(
      'POST',
      '/api/v1/gamificacao/missoes/$codigo/resgatar',
    );
    return GamificacaoAcaoResult(
      mensagem: '${json['mensagem'] ?? 'Missão resgatada!'}',
      painel: GamificacaoPainel.fromJson(
        (json['painel'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<GamificacaoAcaoResult> resgatarRecompensa(String codigo) async {
    final json = await _json(
      'POST',
      '/api/v1/gamificacao/recompensas/$codigo/resgatar',
      data: {'id_cliente': 'loja-${DateTime.now().microsecondsSinceEpoch}'},
    );
    final resgateJson = json['resgate'] as Map<String, dynamic>?;
    return GamificacaoAcaoResult(
      mensagem: '${json['mensagem'] ?? 'Recompensa resgatada!'}',
      painel: GamificacaoPainel.fromJson(
        (json['painel'] as Map<String, dynamic>?) ?? const {},
      ),
      resgate: resgateJson == null
          ? null
          : GamificacaoResgate.fromJson(resgateJson),
    );
  }
}
