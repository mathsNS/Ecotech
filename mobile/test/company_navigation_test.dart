import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/company/company_data.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/widgets/company_navigation.dart';

void main() {
  testWidgets('navegacao da empresa destaca oportunidades e expande menu Mais completo', (
    tester,
  ) async {
    final oportunidades = List.generate(
      3,
      (index) => OportunidadeData(
        id: 'oferta-$index',
        solicitacaoId: 'sol-$index',
        baseId: 'base-1',
        baseNome: 'Base Centro',
        distanciaKm: 2,
        expiraEm: '2026-09-11T15:00:00',
        categorias: const ['celular'],
        pesoEstimadoKg: 1,
        agendadaPara: '2026-09-12T10:00:00',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          oportunidadesEmpresaProvider.overrideWith(
            (ref) async => oportunidades,
          ),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 2,
              mensagens: 5,
              oportunidades: 3,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CompanyNavigation(selectedIndex: 0),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byTooltip('Dashboard'), findsOneWidget);
    expect(find.byTooltip('Operações'), findsOneWidget);
    expect(find.byTooltip('Oportunidades'), findsOneWidget);
    expect(find.byTooltip('Conversas'), findsOneWidget);
    expect(find.byTooltip('Mais'), findsOneWidget);

    await tester.tap(find.byKey(const Key('company_nav_mais')));
    await tester.pumpAndSettle();

    expect(find.text('Menu da Empresa'), findsOneWidget);
    expect(find.text('Pontos de coleta'), findsOneWidget);
    expect(find.text('Bases operacionais'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cadastro operacional e MTR'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Cadastro operacional e MTR'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
