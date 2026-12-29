import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/notifications/push_token_repository.dart';
import '../api/api_providers.dart';

typedef PushTokenFetcher = Future<String?> Function();
typedef PushTokenRefreshStreamFactory = Stream<String> Function();

/// Gerencia inicializacao segura do Firebase Messaging e registro de tokens na API.
/// Degrada silenciosamente quando o Firebase ainda nao foi configurado no build.
class PushNotificationsService {
  PushNotificationsService({
    required this.repository,
    this.tokenFetcher,
    this.tokenRefreshStreamFactory,
    this.plataformaOverride,
  });

  final PushTokenRepository repository;
  final PushTokenFetcher? tokenFetcher;
  final PushTokenRefreshStreamFactory? tokenRefreshStreamFactory;
  final String? plataformaOverride;

  String? _ultimoTokenRegistrado;
  StreamSubscription<String>? _refreshSub;
  bool _firebaseInicializado = false;

  String get _plataforma {
    if (plataformaOverride != null) return plataformaOverride!;
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }

  Future<bool> _garantirFirebase() async {
    if (tokenFetcher != null) return true;
    if (kIsWeb) return false;
    if (_firebaseInicializado || Firebase.apps.isNotEmpty) {
      _firebaseInicializado = true;
      return true;
    }
    try {
      await Firebase.initializeApp();
      _firebaseInicializado = true;
      return true;
    } catch (_) {
      // Sem google-services.json / GoogleService-Info.plist neste build.
      return false;
    }
  }

  Future<String?> _obterToken() async {
    if (tokenFetcher != null) {
      return tokenFetcher!();
    }
    final pronto = await _garantirFirebase();
    if (!pronto) return null;
    try {
      final messaging = FirebaseMessaging.instance;
      final permissao = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permissao.authorizationStatus == AuthorizationStatus.denied) {
        return null;
      }
      return await messaging.getToken();
    } catch (_) {
      return null;
    }
  }

  Stream<String>? _streamRefresh() {
    if (tokenRefreshStreamFactory != null) {
      return tokenRefreshStreamFactory!();
    }
    if (!_firebaseInicializado) return null;
    try {
      return FirebaseMessaging.instance.onTokenRefresh;
    } catch (_) {
      return null;
    }
  }

  Future<void> _registrarRotacionado(String token) async {
    try {
      await repository.registrarToken(token: token, plataforma: _plataforma);
      _ultimoTokenRegistrado = token;
    } catch (_) {
      // Falha de rede na rotacao nao interrompe o app.
    }
  }

  /// Registra o token atual do dispositivo no backend e escuta rotacoes do FCM.
  Future<void> sincronizarSessaoAutenticada() async {
    try {
      final token = await _obterToken();
      if (token != null && token.trim().isNotEmpty) {
        await repository.registrarToken(
          token: token,
          plataforma: _plataforma,
        );
        _ultimoTokenRegistrado = token.trim();
      }
      await _refreshSub?.cancel();
      final stream = _streamRefresh();
      if (stream != null) {
        _refreshSub = stream.listen((novoToken) {
          final limpo = novoToken.trim();
          if (limpo.isEmpty || limpo == _ultimoTokenRegistrado) return;
          unawaited(_registrarRotacionado(limpo));
        });
      }
    } catch (_) {
      // Falha de push nunca deve impedir login ou uso normal do aplicativo.
    }
  }

  /// Desativa o token no backend antes de encerrar a sessao local.
  Future<void> limparSessao() async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    final token = _ultimoTokenRegistrado;
    _ultimoTokenRegistrado = null;
    if (token == null || token.isEmpty) return;
    try {
      await repository.removerToken(token);
    } catch (_) {
      // Mesmo offline ou expirado, nao bloqueia logout.
    }
  }

  void dispose() {
    unawaited(_refreshSub?.cancel());
    _refreshSub = null;
  }
}

final pushTokenRepositoryProvider = Provider<PushTokenRepository>(
  (ref) => PushTokenRepository(ref.watch(apiClientProvider)),
);

final pushNotificationsServiceProvider = Provider<PushNotificationsService>((
  ref,
) {
  final service = PushNotificationsService(
    repository: ref.watch(pushTokenRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
