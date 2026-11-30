import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/citizen/citizen_repository.dart';
import 'package:ecotech_mobile/features/citizen/citizen_controller.dart';
import 'package:ecotech_mobile/features/citizen/solicitacao_detalhes_screen.dart';
import 'package:ecotech_mobile/features/company/widgets/weight_confirmation_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakePesoCitizenRepo extends CitizenRepository {
  String? ultimaDecisao;
  String? ultimoMotivo;

  @override
  Future<SolicitacaoDetalhesData> buscarSolicitacao(String id) async =>
      SolicitacaoDetalhesData(
        id: id,
        estado: 'Coletado',
        pesoEstimadoKg: 2.0,
        pesoConfirmadoKg: 3.0,
        pesoOrigem: 'aferido',
        quantidadeItens: 1,
        pesoInformadoCidadao: true,
        itens: const [],
        fotos: const [],
        historico: const [],
        empresa: 'EcoRecicla',
        statusPeso: 'pendente_aprovacao',
        podeResponderPeso: true,
      );

  @override
  Future<Map<String, dynamic>> responderPesagem(
    String id, {
    required String decisao,
    String motivo = '',
  }) async {
    ultimaDecisao = decisao;
    ultimoMotivo = motivo;
    return {'status_peso': decisao == 'aprovar' ? 'aprovado' : 'em_disputa'};
  }
}

void main() {
  testWidgets('Cidadão pode aprovar peso aferido na tela de detalhes', (
    tester,
  ) async {
    final repo = _FakePesoCitizenRepo();
    final router = GoRouter(
      initialLocation: '/solicitacoes/sol-peso-123',
      routes: [
        GoRoute(
          path: '/solicitacoes/:id',
          builder: (_, state) =>
              SolicitacaoDetalhesScreen(id: state.pathParameters['id']!),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [citizenRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final btn = find.text('Aprovar peso');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(repo.ultimaDecisao, 'aprovar');
  });

  testWidgets('Sheet de pesagem exige justificativa e foto quando divergência >= 20%', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showAuditedWeightSheet(
                context,
                initialWeight: 2.0,
                estimatedWeight: 2.0,
              ),
              child: const Text('Abrir pesagem'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir pesagem'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '3.0');
    await tester.pumpAndSettle();

    expect(find.textContaining('Divergência de +50.0%'), findsOneWidget);
    expect(find.text('Anexar foto da pesagem *'), findsOneWidget);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Divergência >= 20% exige justificativa obrigatória.'),
      findsOneWidget,
    );
  });
}
