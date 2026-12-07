import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/features/citizen/widgets/citizen_navigation.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navegação do cidadão mostra destinos, badges e menu Mais completo', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 2,
              mensagens: 1,
              oportunidades: 0,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: CitizenNavigation(selectedIndex: 0),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Início'), findsOneWidget);
    expect(find.byTooltip('Operações'), findsOneWidget);
    expect(find.byKey(const Key('citizen_nav_add')), findsOneWidget);
    expect(find.byTooltip('Carteira'), findsOneWidget);
    expect(find.byTooltip('Mais'), findsOneWidget);
    // Badge combinado no Mais (2 notificacoes + 1 mensagem = 3)
    expect(find.text('3'), findsOneWidget);

    // Botao central + abre escolha entre coleta domiciliar e ponto de coleta
    await tester.tap(find.byKey(const Key('citizen_nav_add')));
    await tester.pumpAndSettle();
    expect(find.text('Como você quer descartar?'), findsOneWidget);
    expect(find.text('Coleta domiciliar'), findsOneWidget);
    expect(find.text('Levar a um ponto de coleta'), findsOneWidget);
    Navigator.of(tester.element(find.text('Como você quer descartar?'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('citizen_nav_mais')));
    await tester.pumpAndSettle();

    expect(find.text('Menu do Cidadão'), findsOneWidget);
    expect(find.text('Nova solicitação'), findsOneWidget);
    expect(find.text('Pontos de coleta'), findsOneWidget);
    expect(find.text('Minhas entregas'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Conversas'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Conversas'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
