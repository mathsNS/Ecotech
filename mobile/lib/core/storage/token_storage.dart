import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda o token de acesso e o refresh token da API de forma segura no dispositivo,
/// mantendo cache em memoria para evitar leituras repetidas a cada requisicao HTTP.
class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _chaveToken = 'ecotech_access_token';
  static const _chaveRefresh = 'ecotech_refresh_token';

  final FlutterSecureStorage _storage;
  String? _tokenCache;
  bool _tokenCarregado = false;
  String? _refreshCache;
  bool _refreshCarregado = false;

  String? get tokenEmMemoria => _tokenCache;

  Future<void> salvar(String token, {bool persistir = true}) async {
    _tokenCache = token;
    _tokenCarregado = true;
    if (persistir) {
      await _storage.write(key: _chaveToken, value: token);
    } else {
      _refreshCache = null;
      _refreshCarregado = true;
      await _storage.delete(key: _chaveToken);
      await _storage.delete(key: _chaveRefresh);
    }
  }

  Future<String?> ler() async {
    if (_tokenCarregado) return _tokenCache;
    _tokenCache = await _storage.read(key: _chaveToken);
    _tokenCarregado = true;
    return _tokenCache;
  }

  Future<void> salvarRefresh(String token) async {
    _refreshCache = token;
    _refreshCarregado = true;
    await _storage.write(key: _chaveRefresh, value: token);
  }

  Future<String?> lerRefresh() async {
    if (_refreshCarregado) return _refreshCache;
    _refreshCache = await _storage.read(key: _chaveRefresh);
    _refreshCarregado = true;
    return _refreshCache;
  }

  Future<void> limparRefresh() async {
    _refreshCache = null;
    _refreshCarregado = true;
    await _storage.delete(key: _chaveRefresh);
  }

  Future<void> limpar() async {
    _tokenCache = null;
    _tokenCarregado = true;
    _refreshCache = null;
    _refreshCarregado = true;
    await _storage.delete(key: _chaveToken);
    await _storage.delete(key: _chaveRefresh);
  }
}
