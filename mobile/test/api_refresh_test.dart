import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ecotech_mobile/core/api/api_client.dart';
import 'package:ecotech_mobile/core/storage/token_storage.dart';
import 'package:ecotech_mobile/data/auth/auth_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Servidor implements HttpClientAdapter {
  final iniciou = Completer<void>();
  final liberar = Completer<void>();
  final atrasar = Completer<void>();
  int renovacoes = 0;
  int repeticoes = 0;
  int status = 200;
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    ResponseBody resposta(int codigo, Map<String, String> data) =>
        ResponseBody.fromString(
          jsonEncode(data),
          codigo,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
    if (options.path.endsWith('/auth/refresh')) {
      renovacoes++;
      if (!iniciou.isCompleted) iniciou.complete();
      await liberar.future;
      if (offline) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      return resposta(status, {
        'access_token': 'novo',
        'refresh_token': 'proximo',
      });
    }
    if (options.headers['Authorization'] == 'Bearer novo') {
      repeticoes++;
      return resposta(200, {'id': '1', 'nome': 'Ana', 'tipo': 'cidadao'});
    }
    if (options.path.endsWith('/lenta')) await atrasar.future;
    return resposta(401, {'erro': 'Expirado'});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TokenStorage storage;
  late ApiClient api;
  late _Servidor servidor;
  late int expiracoes;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    storage = TokenStorage();
    await storage.salvar('antigo');
    await storage.salvarRefresh('original');
    servidor = _Servidor();
    expiracoes = 0;
    api = ApiClient(
      tokenStorage: storage,
      onUnauthorized: () async {
        expiracoes++;
      },
    );
    api.dio.httpClientAdapter = servidor;
  });

  test('inicialização, upload e 401 tardio compartilham uma rotação', () async {
    final auth = AuthRepository(apiClient: api);
    final lenta = api.dio.get('/lenta');
    final perfil = auth.usuarioAtual();
    final foto = api.dio.post(
      '/foto',
      data: FormData.fromMap({
        'foto': MultipartFile.fromBytes([1, 2, 3], filename: 'foto.png'),
      }),
    );
    final reqs = Future.wait([api.dio.get('/painel'), foto]);
    await servidor.iniciou.future;
    servidor.liberar.complete();
    expect((await perfil)?.id, '1');
    await reqs;
    servidor.atrasar.complete();
    expect((await lenta).statusCode, 200);
    expect(servidor.renovacoes, 1);
    expect(await storage.lerRefresh(), 'proximo');
    expect(expiracoes, 0);
  });

  test('troca de conta descarta a resposta da sessão anterior', () async {
    final chamada = expectLater(
      api.dio.post('/saque'),
      throwsA(isA<DioException>()),
    );
    await servidor.iniciou.future;
    await storage.salvar('outra-conta', persistir: false);
    servidor.liberar.complete();
    await chamada;
    expect(servidor.repeticoes, 0);
    expect(await storage.ler(), 'outra-conta');
    expect(await storage.lerRefresh(), isNull);
    expect(expiracoes, 0);
  });

  test('falha de rede ao renovar preserva a sessão', () async {
    servidor.offline = true;
    servidor.liberar.complete();
    await expectLater(
      api.dio.get('/painel'),
      throwsA(
        isA<DioException>().having((e) => e.response?.statusCode, 'status', 0),
      ),
    );
    expect(await storage.lerRefresh(), 'original');
    expect(expiracoes, 0);
  });

  test('refresh rejeitado expira uma única vez', () async {
    servidor.status = 401;
    final chamadas = Future.wait([
      for (var i = 0; i < 4; i++)
        expectLater(api.dio.get('/painel'), throwsA(isA<DioException>())),
    ]);
    await servidor.iniciou.future;
    servidor.liberar.complete();
    await chamadas;
    expect(servidor.renovacoes, 1);
    expect(await storage.ler(), isNull);
    expect(expiracoes, 1);
  });
}
