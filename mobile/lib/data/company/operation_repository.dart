import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import 'operation_data.dart';

class OperationRepository {
  OperationRepository({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<OperacoesPaginaData> listar({
    String estado = '',
    String busca = '',
    int pagina = 1,
  }) async => OperacoesPaginaData.fromJson(
    await _json(
      'GET',
      '/api/v1/operacoes',
      query: {
        'pagina': pagina,
        'por_pagina': 20,
        if (estado.isNotEmpty) 'estado': estado,
        if (busca.isNotEmpty) 'busca': busca,
      },
    ),
  );

  Future<OperacaoDetalhesData> buscar(String id) async =>
      OperacaoDetalhesData.fromJson(
        await _json('GET', '/api/v1/operacoes/$id'),
      );

  Future<void> aferirPeso(
    String id,
    double pesoKg, {
    String justificativa = '',
    XFile? foto,
  }) async {
    if (foto != null) {
      final form = FormData.fromMap({
        'peso_kg': pesoKg.toString(),
        if (justificativa.isNotEmpty) 'justificativa': justificativa,
        'foto': MultipartFile.fromBytes(
          await foto.readAsBytes(),
          filename: foto.name,
        ),
      });
      try {
        await _apiClient.dio.post('/api/v1/operacoes/$id/peso', data: form);
      } on DioException catch (error) {
        throw _erro(error, 'Não foi possível registrar o peso aferido.');
      }
      return;
    }
    await _json(
      'POST',
      '/api/v1/operacoes/$id/peso',
      data: {
        'peso_kg': pesoKg,
        if (justificativa.isNotEmpty) 'justificativa': justificativa,
      },
    );
  }

  Future<Map<String, dynamic>> confirmarEntregaAntifraude(
    String id, {
    required String codigo,
    required XFile foto,
    required double pesoKg,
    String justificativa = '',
  }) async {
    final form = FormData.fromMap({
      'codigo': codigo,
      'peso_kg': pesoKg.toString(),
      if (justificativa.isNotEmpty) 'justificativa': justificativa,
      'foto': MultipartFile.fromBytes(
        await foto.readAsBytes(),
        filename: foto.name,
      ),
    });
    try {
      final response = await _apiClient.dio.post(
        '/api/v1/operacoes/$id/confirmar-entrega',
        data: form,
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (error) {
      throw _erro(error, 'Não foi possível validar a entrega.');
    }
  }

  Future<Map<String, dynamic>> desistir(String id, String motivo) async =>
      _json('POST', '/api/v1/solicitacoes/$id/desistir', data: {'motivo': motivo});

  Future<Map<String, dynamic>> registrarNoShow(String id, String motivo) async =>
      _json('POST', '/api/v1/solicitacoes/$id/noshow', data: {'motivo': motivo});

  Future<Map<String, dynamic>> cancelarAdmin(String id, String motivo) async =>
      _json('POST', '/api/v1/solicitacoes/$id/cancelar', data: {'motivo': motivo});

  Future<OperacaoDetalhesData> avancar(
    String id, {
    double? pesoKg,
    String? metodo,
    String? estadoProduto,
    double? valorProposto,
    String justificativa = '',
  }) async {
    final json = await _json(
      'POST',
      '/api/v1/operacoes/$id/avancar',
      data: {
        'peso_kg': ?pesoKg,
        'metodo': ?metodo,
        'estado_produto': ?estadoProduto,
        'valor_proposto': ?valorProposto,
        if (justificativa.isNotEmpty) 'justificativa': justificativa,
      },
    );
    return OperacaoDetalhesData.fromJson(
      Map<String, dynamic>.from(json['operacao'] as Map),
    );
  }

  Future<Uint8List> baixarMtr(String id) async {
    try {
      final response = await _apiClient.dio.get<List<int>>(
        '/api/v1/operacoes/$id/mtr',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (error) {
      throw _erro(error, 'Nao foi possivel gerar o MTR.');
    }
  }

  Future<Uint8List> baixarCdf(String id) async {
    try {
      final response = await _apiClient.dio.get<List<int>>(
        '/api/v1/solicitacoes/$id/cdf',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (error) {
      throw _erro(error, 'Não foi possível gerar o Certificado (CDF).');
    }
  }

  Future<Map<String, dynamic>> registrarProtocoloSinir(
    String id,
    String protocoloSinir,
  ) async => _json(
    'POST',
    '/api/v1/operacoes/$id/mtr/sinir',
    data: {'protocolo_sinir': protocoloSinir},
  );

  Future<Uint8List> baixarFoto(String url) async {
    try {
      final response = await _apiClient.dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (error) {
      throw _erro(error, 'Nao foi possivel carregar a foto.');
    }
  }

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await _apiClient.dio.request(
        path,
        queryParameters: query,
        data: data,
        options: Options(method: method),
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (error) {
      throw _erro(error, 'Nao foi possivel concluir a operacao.');
    }
  }

  ApiException _erro(DioException error, String fallback) {
    final body = error.response?.data;
    return ApiException(
      body is Map ? body['erro'] as String? ?? fallback : fallback,
    );
  }
}
