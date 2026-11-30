import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/citizen/citizen_repository.dart';
import 'package:ecotech_mobile/features/citizen/citizen_controller.dart';
import 'package:ecotech_mobile/features/citizen/solicitacao_detalhes_screen.dart';
import 'package:ecotech_mobile/shared/widgets/delivery_qr_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeQrCitizenRepo extends CitizenRepository {
  @override
  Future<SolicitacaoDetalhesData> buscarSolicitacao(String id) async =>
      SolicitacaoDetalhesData(
        id: id,
        estado: 'Solicitado',
        pesoEstimadoKg: 2.0,
        pesoConfirmadoKg: null,
        pesoOrigem: 'estimado',
        quantidadeItens: 1,
        pesoInformadoCidadao: true,
        itens: const [],
        fotos: const [],
        historico: const [],
        empresa: 'EcoColeta',
        podeGerarQr: true,
      );

  @override
  Future<ComprovanteEntregaData> buscarComprovanteEntrega(String id) async =>
      const ComprovanteEntregaData(
        solicitacaoId: 'sol-qr-1',
        tokenQr: 'ECOTECH:sol-qr-1:ECO-7K9M2Q:abcdef1234567890',
        codigoContingencia: 'ECO-7K9M2Q',
        validoDe: '2026-12-08T09:30:00',
        validoAte: '2026-12-08T12:30:00',
      );
}

void main() {
  testWidgets('Cidadão abre QR Code e código de contingência nos detalhes', (
    tester,
  ) async {
    final repo = _FakeQrCitizenRepo();
    final router = GoRouter(
      initialLocation: '/solicitacoes/sol-qr-1',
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

    final btn = find.text('Exibir QR Code de entrega');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    expect(find.text('Comprovante de entrega'), findsOneWidget);
    expect(find.text('ECO-7K9M2Q'), findsOneWidget);
  });

  testWidgets('Sheet da empresa exige código e foto obrigatória na entrega', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showCompanyDeliveryConfirmSheet(
                context,
                estimatedWeight: 2.0,
              ),
              child: const Text('Validar QR'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Validar QR'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'ECO-7K9M2Q');
    await tester.tap(find.text('Validar entrega'));
    await tester.pumpAndSettle();

    expect(
      find.text('É obrigatório anexar a foto do equipamento na entrega.'),
      findsOneWidget,
    );
  });
}
