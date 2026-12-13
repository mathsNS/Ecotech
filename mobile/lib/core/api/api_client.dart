import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'api_config.dart';

typedef UnauthorizedCallback = Future<void> Function();

/// Cliente HTTP unico do app, com o token de acesso anexado automaticamente.
class ApiClient {
  ApiClient({TokenStorage? tokenStorage, this.onUnauthorized})
    : _tokenStorage = tokenStorage ?? TokenStorage(),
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
          if (options.path.endsWith('/auth/refresh')) {
            handler.next(options);
            return;
          }
          final sessao = options.extra.putIfAbsent(
            'sessao',
            () => _tokenStorage.sessao,
          );
          final token = await _tokenStorage.ler();
          if (sessao != _tokenStorage.sessao) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
              ),
            );
            return;
          }
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode == 401 &&
              deveExpirarSessao(error.requestOptions.path)) {
            final req = error.requestOptions;
            final sessao = req.extra['sessao'];
            final enviado = req.headers['Authorization'] as String?;
            if (sessao != _tokenStorage.sessao) {
              handler.next(error);
              return;
            }
            if (req.extra['_retried_refresh'] != true) {
              try {
                final token = await renovarToken(enviado);
                if (token != null && sessao == _tokenStorage.sessao) {
                  req.extra['_retried_refresh'] = true;
                  if (req.data is FormData) {
                    req.data = (req.data as FormData).clone();
                  }
                  handler.resolve(await dio.fetch<dynamic>(req));
                  return;
                }
              } on DioException catch (falha) {
                // A repetição já passou pelos interceptadores. Preserve o erro real.
                handler.next(falha);
                return;
              } catch (falha) {
                handler.reject(DioException(requestOptions: req, error: falha));
                return;
              }
            }
            if (sessao == _tokenStorage.sessao) {
              await _notificarNaoAutorizado(enviado);
            }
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
                  'erro': 'Sem conexão com o servidor. Verifique sua internet e tente novamente.',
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
  TokenStorage get tokenStorage => _tokenStorage;
  final UnauthorizedCallback? onUnauthorized;
  bool _notificandoNaoAutorizado = false;
  final _renovacoes = <int, Future<String?>>{};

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

  Future<String?> renovarToken(String? enviado) {
    final sessao = _tokenStorage.sessao;
    final atual = _tokenStorage.tokenEmMemoria;
    if (atual != null && enviado != 'Bearer $atual') {
      return Future.value(atual);
    }
    return _renovacoes.putIfAbsent(
      sessao,
      () => _renovar(sessao).whenComplete(() {
        _renovacoes.remove(sessao);
      }),
    );
  }

  Future<String?> _renovar(int sessao) async {
    final refresh = await _tokenStorage.lerRefresh();
    if (refresh == null || refresh.isEmpty || sessao != _tokenStorage.sessao) {
      return null;
    }
    try {
      final resp = await dio.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refresh},
      );
      if (sessao != _tokenStorage.sessao) return null;
      final access = resp.data?['access_token'];
      final proximo = resp.data?['refresh_token'];
      if (access is! String ||
          access.isEmpty ||
          proximo is! String ||
          proximo.isEmpty) {
        throw DioException(requestOptions: resp.requestOptions, response: resp);
      }
      await _tokenStorage.salvarRenovacao(access, proximo);
      return sessao == _tokenStorage.sessao ? access : null;
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) return null;
      rethrow;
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
