import 'dart:async';

import 'package:ecotech_mobile/core/api/api_client.dart';
import 'package:ecotech_mobile/core/notifications/push_notifications_service.dart';
import 'package:ecotech_mobile/data/notifications/push_token_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePushTokenRepository extends PushTokenRepository {
  _FakePushTokenRepository() : super(ApiClient());

  final List<Map<String, String>> registrados = [];
  final List<String> removidos = [];

  @override
  Future<void> registrarToken({
    required String token,
    required String plataforma,
  }) async {
    registrados.add({'token': token, 'plataforma': plataforma});
  }

  @override
  Future<void> removerToken(String token) async {
    removidos.add(token);
  }
}

void main() {
  test(
    'registra token FCM na sessao, acompanha rotacao e remove no logout',
    () async {
      final repo = _FakePushTokenRepository();
      final refreshController = StreamController<String>.broadcast();
      final service = PushNotificationsService(
        repository: repo,
        tokenFetcher: () async => 'fcm_token_inicial_123456',
        tokenRefreshStreamFactory: () => refreshController.stream,
        plataformaOverride: 'android',
      );

      await service.sincronizarSessaoAutenticada();
      expect(repo.registrados, [
        {'token': 'fcm_token_inicial_123456', 'plataforma': 'android'},
      ]);

      refreshController.add('fcm_token_rotacionado_7890');
      await Future<void>.delayed(Duration.zero);
      expect(repo.registrados.length, 2);
      expect(repo.registrados.last['token'], 'fcm_token_rotacionado_7890');

      await service.limparSessao();
      expect(repo.removidos, ['fcm_token_rotacionado_7890']);

      await refreshController.close();
      service.dispose();
    },
  );
}
