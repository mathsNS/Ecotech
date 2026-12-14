import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/admin/admin_data.dart';
import 'package:ecotech_mobile/data/admin/admin_repository.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/features/admin/admin_controller.dart';
import 'package:ecotech_mobile/features/admin/despacho_admin_screen.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdminRepo extends AdminRepository {
  String? saquePagoId;
  String? saqueProtocolo;
  String? alertaResolvidoId;

  @override
  Future<void> decidirSaque(
    String id, {
    required String acao,
    String protocolo = '',
    String motivo = '',
  }) async {
    saquePagoId = id;
    saqueProtocolo = protocolo;
  }

  @override
  Future<void> resolverSubfaturamento(
    String alertaId, {
    String nota = '',
  }) async {
    alertaResolvidoId = alertaId;
  }
}

void main() {
  testWidgets('central admin exibe pendencias e executa pagamento Pix e revisao de subfaturamento', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    const despacho = DespachoAdminData(
      metricas: {'solicitacoes_ofertadas': 5, 'aceitas': 4},
      resumo: [],
      pendentes: [],
      destinatarios: [],
      atribuicoes: [],
      inconsistencias: InconsistenciasAdminData(
        totalPendencias: 2,
        saquesPendentes: [
          SaquePendenteAdminData(
            id: 'saq-1',
            usuarioNome: 'Joao Silva',
            valor: 45.0,
            metodo: 'Pix',
            titular: 'Joao Silva',
            chavePix: 'joao@pix.br',
          ),
        ],
        alertasSubfaturamento: [
          AlertaSubfaturamentoAdminData(
            id: 'al-1',
            solicitacaoId: 'sol-12345678',
            empresaNome: 'Recicla Kariri',
            classe: 'telefonia',
            valorPropostoReais: 100.0,
            valorFinalReais: 40.0,
            motivo: 'Queda > 30%',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(repo),
          despachoAdminProvider.overrideWith((ref) async => despacho),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 0,
              mensagens: 0,
              oportunidades: 0,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const DespachoAdminScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Despacho'), findsOneWidget);
    expect(find.text('2 pendências para revisar'), findsOneWidget);
    expect(find.textContaining('joao@pix.br'), findsOneWidget);

    await tester.tap(find.byKey(const Key('saque_pagar_saq-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('admin_acao_texto_input')),
      'PIX-E2E-123',
    );
    await tester.tap(find.byKey(const Key('admin_acao_confirmar_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.saquePagoId, 'saq-1');
    expect(repo.saqueProtocolo, 'PIX-E2E-123');

    await tester.scrollUntilVisible(
      find.byKey(const Key('subfat_resolver_al-1')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('subfat_resolver_al-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('subfat_resolver_al-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('admin_acao_texto_input')),
      'Auditado e ok',
    );
    await tester.tap(find.byKey(const Key('admin_acao_confirmar_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.alertaResolvidoId, 'al-1');
  });
}
