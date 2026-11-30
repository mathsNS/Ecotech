import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda o token de acesso e o refresh token da API de forma segura no dispositivo.
class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _chaveToken = 'ecotech_access_token';
  static const _chaveRefresh = 'ecotech_refresh_token';

  final FlutterSecureStorage _storage;

  Future<void> salvar(String token) =>
      _storage.write(key: _chaveToken, value: token);

  Future<String?> ler() => _storage.read(key: _chaveToken);

  Future<void> salvarRefresh(String token) =>
      _storage.write(key: _chaveRefresh, value: token);

  Future<String?> lerRefresh() => _storage.read(key: _chaveRefresh);

  Future<void> limparRefresh() => _storage.delete(key: _chaveRefresh);

  Future<void> limpar() async {
    await _storage.delete(key: _chaveToken);
    await _storage.delete(key: _chaveRefresh);
  }
}
