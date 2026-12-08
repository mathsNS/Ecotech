import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/company/operation_data.dart';
import 'package:ecotech_mobile/data/dashboard/dashboard_data.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/features/auth/auth_controller.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/communication/conversas_screen.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/operacao_detalhes_screen.dart';
import 'package:ecotech_mobile/features/company/operacoes_empresa_screen.dart';
import 'package:ecotech_mobile/features/company/widgets/operational_form.dart';
import 'package:ecotech_mobile/features/dashboard/company_dashboard_view.dart';
import 'package:ecotech_mobile/shared/widgets/delivery_qr_sheet.dart';
import 'package:ecotech_mobile/shared/widgets/onboarding_help_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _CompanyAuth extends AuthController {
  @override
  Future<Usuario?> build() async =>
      const Usuario(id: 'emp-1', nome: 'Recicla Cariri', tipo: 'empresa');
}

void main() {
  testWidgets(
    'cards de resumo em OperacoesEmpresaScreen aplicam e limpam filtro de status',
    (tester) async {
      final consultas = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_CompanyAuth.new),
            oportunidadesEmpresaProvider.overrideWith((ref) async => const []),
            badgesProvider.overrideWith(
              (ref) async => const BadgesData(
                notificacoes: 0,
                mensagens: 0,
                oportunidades: 0,
              ),
            ),
            operacoesEmpresaProvider.overrideWith((ref, query) async {
              consultas.add(query.estado);
              return const OperacoesPaginaData(
                operacoes: [],
                estatisticas: {
                  'pendentes': 2,
                  'em_coleta': 3,
                  'processando': 1,
                  'finalizadas': 4,
                },
                pagina: 1,
                totalPaginas: 1,
                total: 0,
              );
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const OperacoesEmpresaScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('operacoes_card_em_coleta')));
      await tester.pumpAndSettle();
      expect(consultas.last, 'Coletado');

      await tester.tap(find.byKey(const Key('operacoes_card_finalizadas')));
      await tester.pumpAndSettle();
      expect(consultas.last, 'finalizadas');

      // Tocar novamente no mesmo card limpa o filtro (volta para Todos os estados)
      await tester.tap(find.byKey(const Key('operacoes_card_finalizadas')));
      await tester.pumpAndSettle();
      final chipTodos = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('Todos os estados'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(chipTodos.selected, isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OperacaoDetalhesScreen exibe card de acoes principais no topo e resumo de finalizacao',
    (tester) async {
      final detalhes = OperacaoDetalhesData(
        id: 'op-top-01',
        cidadao: 'Maria Lima',
        estado: 'Em Processamento',
        pesoKg: 4.8,
        pesoEstimadoKg: 5.0,
        pesoConfirmadoKg: 4.8,
        pesoOrigem: 'aferido',
        pesoInformadoCidadao: true,
        diferencaPesoRelevante: false,
        quantidadeItens: 1,
        dataCriacao: DateTime(2026, 12, 7),
        itens: const [],
        fotos: const [],
        historico: const [],
        podeAvancar: true,
        exigePeso: false,
        exigeAvaliacao: true,
        mtrDisponivel: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            operacaoDetalhesProvider.overrideWith((ref, id) async => detalhes),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const OperacaoDetalhesScreen(id: 'op-top-01'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('operacao_card_acoes_principais')),
        findsOneWidget,
      );
      expect(find.text('Avaliar e finalizar'), findsOneWidget);

      await tester.tap(find.text('Avaliar e finalizar'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('avaliacao_resumo_finalizacao')),
        findsOneWidget,
      );
      expect(find.text('RESUMO DE FINALIZAÇÃO'), findsOneWidget);
    },
  );

  testWidgets(
    'QR Code do cidadao usa QrImageView real e sheet da empresa aceita leitura por camera',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showCitizenDeliveryQrSheet(
                      context,
                      const ComprovanteEntregaData(
                        solicitacaoId: 'sol-qr-1',
                        tokenQr: 'TOKEN-REAL-QR-123',
                        codigoContingencia: 'ECO-998877',
                      ),
                    ),
                    child: const Text('Abrir QR Cidadao'),
                  ),
                  ElevatedButton(
                    onPressed: () => showCompanyDeliveryConfirmSheet(
                      context,
                      estimatedWeight: 3.5,
                      onScanQr: () async => 'TOKEN-REAL-QR-123',
                    ),
                    child: const Text('Abrir Confirmacao Empresa'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir QR Cidadao'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      Navigator.of(tester.element(find.byType(QrImageView))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Confirmacao Empresa'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn_escanear_qr_camera')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_escanear_qr_camera')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('qr_lido_badge')), findsOneWidget);
      expect(find.text('TOKEN-REAL-QR-123'), findsOneWidget);
    },
  );

  testWidgets(
    'chat da empresa destaca codigo da coleta antes do nome do cidadao',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_CompanyAuth.new),
            oportunidadesEmpresaProvider.overrideWith((ref) async => const []),
            badgesProvider.overrideWith(
              (ref) async => const BadgesData(
                notificacoes: 0,
                mensagens: 1,
                oportunidades: 0,
              ),
            ),
            conversasProvider.overrideWith(
              (ref) async => const [
                ConversaData(
                  solicitacaoId: 'coleta99-abcd',
                  contatoNome: 'Carlos Souza',
                  contatoTipo: 'cidadao',
                  estado: 'Coletado',
                  ultimaMensagem: 'Estou no portão',
                  ultimaMensagemEm: '2026-12-07T14:00:00',
                  naoLidas: 1,
                  encerrada: false,
                ),
              ],
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ConversasScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('conversa_coleta_destaque_coleta99-abcd')),
        findsOneWidget,
      );
      expect(find.text('Coleta #coleta99'), findsOneWidget);
      expect(find.text('Carlos Souza'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Dashboard Empresa destaca PNRS e OperationalForm controla dois raios na Base',
    (tester) async {
      final dash = DashboardData(
        tipo: 'empresa',
        usuario: const Usuario(
          id: 'emp-1',
          nome: 'Recicla Cariri',
          tipo: 'empresa',
        ),
        metricas: const {
          'peso_processado_kg': 120.0,
          'finalizadas': 14,
          'ativas': 3,
          'saldo': 1850.0,
        },
        meses: const [],
        categorias: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: CompanyDashboardView(data: dash, onRefresh: () async {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard_empresa_pnrs_card')), findsOneWidget);
      expect(
        find.byKey(const Key('dashboard_empresa_btn_relatorios')),
        findsOneWidget,
      );

      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OperationalForm(
              title: 'Nova base operacional',
              initialRadius: 30,
              initialHomeCollectionRadius: 15,
              initialHomeCollection: true,
              onSave: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('base_raio_atendimento_input')), findsOneWidget);
      expect(find.byKey(const Key('base_raio_domiciliar_input')), findsOneWidget);

      await tester.tap(find.byKey(const Key('base_coleta_domiciliar_switch')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('base_raio_domiciliar_input')), findsNothing);
    },
  );

  testWidgets('Onboarding 3 passos e Duvidas Rapidas funcionam para empresa', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showQuickFaqSheet(context, tipo: 'empresa'),
              child: const Text('Abrir FAQ'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir FAQ'));
    await tester.pumpAndSettle();
    expect(find.text('Dúvidas rápidas'), findsOneWidget);
    expect(
      find.text('Qual a diferença entre Base Operacional e Ponto de Coleta?'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('faq_rever_tutorial_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Guia rápido · Empresa'), findsOneWidget);
    expect(find.text('Bases Operacionais vs Pontos de Coleta'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding_avancar_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding_avancar_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Começar a usar'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_avancar_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Guia rápido · Empresa'), findsNothing);
  });
}
