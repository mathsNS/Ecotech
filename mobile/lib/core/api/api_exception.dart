import 'package:dio/dio.dart';

const mensagemSemConexao =
    'Sem conexão com o servidor. Verifique sua internet e tente novamente.';

bool falhaDeConexao(DioException erro) =>
    erro.response?.statusCode == 0 ||
    erro.type == DioExceptionType.connectionError ||
    erro.type == DioExceptionType.connectionTimeout ||
    erro.type == DioExceptionType.receiveTimeout ||
    erro.type == DioExceptionType.sendTimeout;

String mensagemDeErro(Object erro, String alternativa) {
  if (erro is DioException && falhaDeConexao(erro)) return mensagemSemConexao;
  if (erro is ApiException) return erro.mensagem;
  return alternativa;
}

/// Erro de negócio vindo da API com mensagem pronta para exibição.
class ApiException implements Exception {
  ApiException(this.mensagem);

  final String mensagem;

  @override
  String toString() => mensagem;
}
