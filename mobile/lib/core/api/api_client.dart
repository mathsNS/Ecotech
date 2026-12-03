import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'api_config.dart';

typedef UnauthorizedCallback = Future<void> Function();

/// Cliente HTTP unico do app, com o token de acesso anexado automaticamente.
class ApiClient {
  ApiClient({
    TokenStorage? tokenStorage,
    this.onUnauthorized,
  }) : _tokenStorage = tokenStorage ?? TokenStorage(),
       dio = Dio(
         BaseOptions(
           baseUrl: ApiConfig.baseUrl,
           connectTimeout: const Duration(seconds: 15),
           receiveTimeout: const Duration(seconds: 15),
         ),
       ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStorage.ler();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401 &&
              deveExpirarSessao(error.requestOptions.path)) {
            if (error.requestOptions.extra['_retried_refresh'] != true) {
              final novoToken = await _tentarRenovarToken();
              if (novoToken != null) {
                final req = error.requestOptions;
                req.extra['_retried_refresh'] = true;
                req.headers['Authorization'] = 'Bearer $novoToken';
                try {
                  final response = await dio.fetch<dynamic>(req);
                  handler.resolve(response);
                  return;
                } on DioException catch (retryError) {
                  error = retryError;
                }
              }
            }
            final authEnviado =
                error.requestOptions.headers['Authorization'] as String?;
            await _notificarNaoAutorizado(authEnviado);
            handler.next(error);
            return;
          }
          final offline =
              error.type == DioExceptionType.connectionError ||
              error.type == DioExceptionType.connectionTimeout ||
              error.type == DioExceptionType.receiveTimeout ||
              error.type == DioExceptionType.sendTimeout;
          if (!offline) {
            handler.next(error);
            return;
          }
          handler.reject(
            error.copyWith(
              response: Response<Map<String, dynamic>>(
                requestOptions: error.requestOptions,
                statusCode: 0,
                data: const {
                  'erro':
                      'Sem conexão com o servidor. Verifique sua internet e tente novamente.',
                },
              ),
            ),
          );
        },
      ),
    );
  }

  final Dio dio;
  final TokenStorage _tokenStorage;
  final UnauthorizedCallback? onUnauthorized;
  bool _notificandoNaoAutorizado = false;

  static bool deveExpirarSessao(String path) {
    final normalizado = path.trim().toLowerCase();
    return !normalizado.endsWith('/auth/login') &&
        !normalizado.endsWith('/auth/registrar') &&
        !normalizado.endsWith('/auth/refresh') &&
        !normalizado.endsWith('/auth/logout') &&
        !normalizado.endsWith('/auth/esqueci-senha') &&
        !normalizado.endsWith('/auth/redefinir-senha') &&
        !normalizado.endsWith('/auth/me') &&
        !normalizado.endsWith('/perfil/excluir-conta');
  }

  Future<String?> _tentarRenovarToken() async {
    try {
      final refresh = await _tokenStorage.lerRefresh();
      if (refresh == null || refresh.isEmpty) return null;
      final clientRefresh = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final resp = await clientRefresh.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refresh},
      );
      final body = resp.data;
      final novoAccess = body?['access_token'] as String?;
      final novoRefresh = body?['refresh_token'] as String?;
      if (novoAccess == null || novoAccess.isEmpty) return null;
      await _tokenStorage.salvar(novoAccess);
      if (novoRefresh != null && novoRefresh.isNotEmpty) {
        await _tokenStorage.salvarRefresh(novoRefresh);
      }
      return novoAccess;
    } catch (_) {
      return null;
    }
  }

  Future<void> _notificarNaoAutorizado([String? authHeaderEnviado]) async {
    if (_notificandoNaoAutorizado) return;
    final tokenAtual = _tokenStorage.tokenEmMemoria;
    if (authHeaderEnviado != null &&
        tokenAtual != null &&
        tokenAtual.isNotEmpty &&
        authHeaderEnviado != 'Bearer $tokenAtual') {
      // Ignora 401 atrasado de uma sessao anterior apos login/cadastro recente.
      return;
    }
    _notificandoNaoAutorizado = true;
    try {
      try {
        await _tokenStorage.limpar();
      } catch (_) {
        // Ignora erro de canal local para nao impedir limpeza de estado.
      }
      try {
        await onUnauthorized?.call();
      } catch (_) {
        // Nao bloqueia a propagacao do erro HTTP original.
      }
    } finally {
      _notificandoNaoAutorizado = false;
    }
  }
}
