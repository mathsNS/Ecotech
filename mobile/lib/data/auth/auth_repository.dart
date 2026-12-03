import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/storage/token_storage.dart';
import '../models/usuario.dart';

/// Fala com /api/v1/auth/*. Nenhuma regra de negocio aqui, so tradução HTTP.
class AuthRepository {
  AuthRepository({ApiClient? apiClient, TokenStorage? tokenStorage})
    : _apiClient = apiClient ?? ApiClient(),
      _tokenStorage = tokenStorage ?? TokenStorage();

  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;

  Future<Usuario> login({
    required String tipo,
    required String credencial,
    required String senha,
    bool lembrarMe = false,
  }) async {
    final corpo = await _post('/api/v1/auth/login', {
      'tipo': tipo,
      'credencial': credencial,
      'senha': senha,
      'lembrar_me': lembrarMe,
    });
    return _salvarTokenERetornarUsuario(corpo, persistir: lembrarMe);
  }

  Future<Usuario> registrar({
    required String tipo,
    required String nome,
    required String email,
    required String senha,
    required String senhaConfirmacao,
    String? cpf,
    String? cnpj,
    String? razaoSocial,
  }) async {
    final corpo = await _post('/api/v1/auth/registrar', {
      'tipo': tipo,
      'nome': nome,
      'email': email,
      'senha': senha,
      'senha_confirmacao': senhaConfirmacao,
      'cpf': ?cpf,
      'cnpj': ?cnpj,
      'razao_social': ?razaoSocial,
      'aceite_termos': true,
      'termos_versao': '2026.1',
      'privacidade_versao': '2026.1',
    });
    return _salvarTokenERetornarUsuario(corpo, persistir: false);
  }

  Future<void> limparSessaoLocal() => _tokenStorage.limpar();

  Future<Usuario?> usuarioAtual() async {
    final token = await _tokenStorage.ler();
    final refresh = await _tokenStorage.lerRefresh();
    if (token == null && refresh == null) return null;

    if (token != null) {
      try {
        final resposta = await _apiClient.dio.get('/api/v1/auth/me');
        return Usuario.fromJson(resposta.data as Map<String, dynamic>);
      } on DioException catch (erro) {
        if (erro.response?.statusCode != 401) rethrow;
      }
    }

    if (refresh != null && refresh.isNotEmpty) {
      try {
        final corpo = await _post('/api/v1/auth/refresh', {
          'refresh_token': refresh,
        });
        return await _salvarTokenERetornarUsuario(corpo);
      } catch (_) {
        // Refresh invalido ou expirado -> limpa sessao local.
      }
    }

    await _tokenStorage.limpar();
    return null;
  }

  Future<void> logout() async {
    try {
      final refresh = await _tokenStorage.lerRefresh();
      await _apiClient.dio.post(
        '/api/v1/auth/logout',
        data: {
          if (refresh != null && refresh.isNotEmpty) 'refresh_token': refresh,
        },
      );
    } catch (_) {
      // Mesmo offline ou com token expirado, limpa armazenamento local.
    } finally {
      await _tokenStorage.limpar();
    }
  }

  Future<Map<String, dynamic>> esqueciSenha(String email) =>
      _post('/api/v1/auth/esqueci-senha', {'email': email.trim()});

  Future<Map<String, dynamic>> redefinirSenha({
    required String token,
    required String novaSenha,
    required String confirmacao,
  }) => _post('/api/v1/auth/redefinir-senha', {
    'token': token.trim(),
    'nova_senha': novaSenha,
    'nova_senha_confirmacao': confirmacao,
  });

  Future<Map<String, dynamic>> _post(
    String caminho,
    Map<String, dynamic> corpo,
  ) async {
    try {
      final resposta = await _apiClient.dio.post(caminho, data: corpo);
      return resposta.data as Map<String, dynamic>;
    } on DioException catch (erro) {
      final mensagem = erro.response?.data is Map
          ? (erro.response?.data['erro'] as String? ??
                'Erro inesperado, tente novamente.')
          : 'Nao foi possivel conectar ao servidor.';
      throw ApiException(mensagem);
    }
  }

  Future<Usuario> _salvarTokenERetornarUsuario(
    Map<String, dynamic> corpo, {
    bool persistir = true,
  }) async {
    final refresh = corpo['refresh_token'] as String?;
    final devePersistir = persistir || (refresh != null && refresh.isNotEmpty);
    await _tokenStorage.salvar(
      corpo['access_token'] as String,
      persistir: devePersistir,
    );
    if (devePersistir && refresh != null && refresh.isNotEmpty) {
      await _tokenStorage.salvarRefresh(refresh);
    } else if (devePersistir) {
      await _tokenStorage.limparRefresh();
    }
    return Usuario.fromJson(corpo['usuario'] as Map<String, dynamic>);
  }
}
