import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/admin/admin_data.dart';
import 'package:ecotech_mobile/features/admin/widgets/conciliacao_financeira_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/tela_compacta.dart';

void main() {
  setUpAll(carregarFonteDoApp);

  testWidgets('conciliação mostra origem e extrato em tela compacta', (
    tester,
  ) async {
    configurarTelaCompacta(tester, 1.5);
    final dados = InconsistenciasAdminData.fromJson({
      'conciliacao_financeira': {
        'total': 1,
        'itens': [
          {
            'grupo': 'repasse',
            'referencia': 'coleta-1234',
            'motivo': 'Valor do repasse divergente',
            'valor_referencia': 40,
            'valor_registrado': 39.99,
          },
        ],
      },
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            children: [ConciliacaoFinanceiraCard(dados.conciliacao!)],
          ),
        ),
      ),
    );
    expect(find.text('1 registro para conferir'), findsOneWidget);
    await tester.tap(find.text('Conciliação financeira'));
    await tester.pumpAndSettle();
    expect(find.text('Coleta #coleta-1234'), findsOneWidget);
    expect(find.text('R\$ 40,00'), findsOneWidget);
    expect(find.text('R\$ 39,99'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
