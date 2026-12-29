import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../api/api_config.dart';

/// Observabilidade e crash reporting mobile (Sentry Flutter) com filtro LGPD.
class AppObservability {
  AppObservability._();

  static const sentryDsn = String.fromEnvironment(
    'ECOTECH_SENTRY_DSN',
    defaultValue: '',
  );

  static const _chavesSensiveis = <String>{
    'authorization',
    'cookie',
    'token',
    'access_token',
    'refresh_token',
    'senha',
    'senha_atual',
    'password',
    'cpf',
    'cnpj',
    'chave_pix',
  };

  /// Remove dados pessoais sensiveis e credenciais antes do envio ao Sentry.
  static Map<String, dynamic> sanitizarMapaPii(Map<String, dynamic> mapa) {
    final saida = <String, dynamic>{};
    for (final entry in mapa.entries) {
      final k = entry.key.trim().toLowerCase();
      final sensivel =
          _chavesSensiveis.contains(k) ||
          k.contains('senha') ||
          k.contains('password') ||
          k.contains('token') ||
          k.contains('secret') ||
          k.contains('chave_pix');
      if (sensivel) {
        saida[entry.key] = '[REDACTED]';
      } else if (entry.value is Map) {
        saida[entry.key] = sanitizarMapaPii(
          Map<String, dynamic>.from(entry.value as Map),
        );
      } else {
        saida[entry.key] = entry.value;
      }
    }
    return saida;
  }

  static SentryEvent? _filtrarEventoLgpd(SentryEvent event, Hint _) {
    final req = event.request;
    if (req != null) {
      if (req.headers.isNotEmpty) {
        final headersLimpos = sanitizarMapaPii(
          Map<String, dynamic>.from(req.headers),
        ).map((k, v) => MapEntry(k, v.toString()));
        req.headers = headersLimpos;
      }
      req.cookies = null;
    }
    return event;
  }

  /// Inicia o app diretamente quando sem DSN ou envolvido pelo Sentry em producao.
  static Future<void> runGuarded(VoidCallback appRunner) async {
    if (sentryDsn.trim().isEmpty) {
      appRunner();
      return;
    }
    await SentryFlutter.init((options) {
      options.dsn = sentryDsn.trim();
      options.environment = ApiConfig.environment;
      options.sendDefaultPii = false;
      options.tracesSampleRate = kReleaseMode ? 0.05 : 0.0;
      options.beforeSend = _filtrarEventoLgpd;
    }, appRunner: appRunner);
  }
}
