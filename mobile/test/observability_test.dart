import 'package:ecotech_mobile/core/observability/app_observability.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sanitizarMapaPii remove credenciais e PII sensiveis (LGPD)', () {
    final limpo = AppObservability.sanitizarMapaPii({
      'Authorization': 'Bearer abc.def',
      'cpf': '12345678909',
      'chave_pix': 'teste@pix.com',
      'nested': {'senha_atual': 'Segredo123', 'rota': '/carteira'},
      'status': 500,
    });

    expect(limpo['Authorization'], '[REDACTED]');
    expect(limpo['cpf'], '[REDACTED]');
    expect(limpo['chave_pix'], '[REDACTED]');
    expect((limpo['nested'] as Map)['senha_atual'], '[REDACTED]');
    expect((limpo['nested'] as Map)['rota'], '/carteira');
    expect(limpo['status'], 500);
  });
}
