import '../../core/api/api_client.dart';

/// Sincroniza tokens de dispositivo FCM com `/api/v1/dispositivos/push-token`.
class PushTokenRepository {
  PushTokenRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<void> registrarToken({
    required String token,
    required String plataforma,
  }) async {
    final limpo = token.trim();
    if (limpo.isEmpty) return;
    await _apiClient.dio.post(
      '/api/v1/dispositivos/push-token',
      data: {'token': limpo, 'plataforma': plataforma},
    );
  }

  Future<void> removerToken(String token) async {
    final limpo = token.trim();
    if (limpo.isEmpty) return;
    await _apiClient.dio.delete(
      '/api/v1/dispositivos/push-token',
      data: {'token': limpo},
    );
  }
}
