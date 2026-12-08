import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/api_providers.dart';
import 'catalogo_data.dart';

final catalogoRepositoryProvider = Provider<CatalogoRepository>(
  (ref) => CatalogoRepository(ref.watch(apiClientProvider)),
);

final catalogoProdutosProvider = FutureProvider<CatalogoProdutosData>(
  (ref) => ref.watch(catalogoRepositoryProvider).obterCatalogo(),
);

class CatalogoRepository {
  CatalogoRepository(this._api);

  final ApiClient _api;

  Future<CatalogoProdutosData> obterCatalogo({
    String busca = '',
    String categoria = '',
  }) async {
    try {
      final resp = await _api.dio.get<dynamic>(
        '/api/v1/catalogo',
        queryParameters: {
          if (busca.trim().isNotEmpty) 'q': busca.trim(),
          if (categoria.trim().isNotEmpty) 'categoria': categoria.trim(),
        },
      );
      if (resp.data is Map<String, dynamic>) {
        return CatalogoProdutosData.fromJson(resp.data as Map<String, dynamic>);
      }
      if (resp.data is Map) {
        return CatalogoProdutosData.fromJson(
          Map<String, dynamic>.from(resp.data as Map),
        );
      }
      throw ApiException('Resposta inesperada ao carregar o catálogo.');
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['erro'] != null) {
        throw ApiException(data['erro'].toString());
      }
      throw ApiException(
        'Não foi possível carregar o catálogo agora. Tente novamente.',
      );
    }
  }
}
