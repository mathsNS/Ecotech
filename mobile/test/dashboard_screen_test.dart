import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecotech_mobile/data/dashboard/dashboard_data.dart';
import 'package:ecotech_mobile/data/dashboard/dashboard_repository.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/core/api/api_exception.dart';
import 'package:ecotech_mobile/core/theme/app_colors.dart';
import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/dashboard/dashboard_controller.dart';
import 'package:ecotech_mobile/features/dashboard/dashboard_screen.dart';

import 'helpers/tela_compacta.dart';

class _DashboardRepositoryFake implements DashboardRepository {
  _DashboardRepositoryFake(this.dados);

  final DashboardData dados;
  Object? erro;

  @override
  Future<DashboardData> carregar() async {
    if (erro != null) throw erro!;
    return dados;
  }
}

DashboardData _dashboard(String tipo) {
  final metricas = switch (tipo) {
    'empresa' => <String, dynamic>{
      'finalizadas': 12,
      'ativas': 3,
      'peso_processado_kg': 140.5,
      'saldo': 320.0,
      'co2_evitado_kg': 421.5,
      'taxa_reciclagem_percentual': 75.0,
    },
    'administrador' => <String, dynamic>{
      'peso_total_kg': 850,
      'solicitacoes': 40,
      'ativas': 8,
      'finalizadas': 32,
      'impacto_evitado_kg': 1200,
      'receita': 415.5,
    },
    _ => <String, dynamic>{
      'saldo': 18.5,
      'pontos': 450,
      'tier': 'Prata',
      'dispositivos': 7,
    },
  };
  return DashboardData(
    tipo: tipo,
    usuario: Usuario(
      id: 'usuario-1',
      nome: 'João Silva',
      tipo: tipo,
      email: 'joao@example.com',
    ),
    metricas: metricas,
    missao: tipo == 'cidadao'
        ? {
            'titulo': 'Recicle 15 aparelhos',
            'atual': 7,
            'meta': 15,
            'recompensa_pontos': 150,
          }
        : null,
    proximoTier: tipo == 'cidadao'
        ? {'nome': 'Ouro', 'meta': 600, 'progresso_percentual': 75}
        : null,
    meses: tipo == 'empresa'
        ? const [
            MesDashboard('04/26', 0),
            MesDashboard('05/26', 0),
            MesDashboard('06/26', 0),
            MesDashboard('07/26', 0),
            MesDashboard('08/26', 140.5),
            MesDashboard('09/26', 0),
          ]
        : const [],
    categorias: tipo == 'empresa'
        ? const [
            CategoriaDashboard('Computadores', 90),
            CategoriaDashboard('Eletrodomésticos', 50.5),
          ]
        : const [],
    totalEmProcessamento: tipo == 'empresa' ? 3 : 0,
    totalEntregasConcluidas: tipo == 'cidadao' ? 10 : 0,
    entregas: tipo == 'cidadao'
        ? const [
            EntregaResumo(
              id: 'entrega-1',
              valor: 40.2,
              empresa: 'GreenCycle Nordeste',
              data: '2026-04-12',
              status: 'Finalizado',
            ),
            EntregaResumo(
              id: 'entrega-2',
              valor: 12.4,
              empresa: 'TechLixo Soluções',
              data: '2026-03-28',
              status: 'Finalizado',
            ),
            EntregaResumo(
              id: 'entrega-3',
              valor: 5.4,
              empresa: 'Recicla Kariri',
              data: '2026-03-15',
              status: 'Finalizado',
            ),
            EntregaResumo(
              id: 'entrega-4',
              valor: 3.68,
              empresa: 'Recicla Kariri',
              data: '2026-02-28',
              status: 'Cancelado',
            ),
          ]
        : const [],
    emProcessamento: tipo == 'empresa'
        ? [
            SolicitacaoResumo(
              id: '471da929-abcd',
              cidadao: 'João Silva',
              estado: 'EM_PROCESSAMENTO',
              pesoKg: 1.44,
              dataCriacao: DateTime(2026, 8, 31),
              baseOperacional: 'Recicla Kariri - Centro de Triagem',
            ),
            SolicitacaoResumo(
              id: '8ed47b81-abcd',
              cidadao: 'Maria Silva',
              estado: 'EM_PROCESSAMENTO',
              pesoKg: 42.5,
              dataCriacao: DateTime(2026, 8, 31),
              baseOperacional: 'Recicla Kariri - Centro de Triagem',
            ),
            SolicitacaoResumo(
              id: 'terceira-solicitacao',
              cidadao: 'José Lima',
              estado: 'EM_PROCESSAMENTO',
              pesoKg: 5,
              dataCriacao: DateTime(2026, 8, 30),
            ),
          ]
        : const [],
  );
}

Future<void> _abrir(WidgetTester tester, String tipo) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(
          _DashboardRepositoryFake(_dashboard(tipo)),
        ),
        badgesProvider.overrideWith(
          (ref) async =>
              const BadgesData(notificacoes: 4, mensagens: 0, oportunidades: 0),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const DashboardScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(carregarFonteDoApp);

  testWidgets('painel offline explica a falha e permite tentar novamente', (
    tester,
  ) async {
    configurarTelaCompacta(tester, 1.5);
    final repo = _DashboardRepositoryFake(_dashboard('cidadao'))
      ..erro = ApiException(mensagemSemConexao);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(repo),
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
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    final icone = tester.widget<Icon>(find.byIcon(Icons.cloud_off_outlined));
    expect(icone.color, AppColors.textLight);
    repo.erro = ApiException('Acesso negado.');
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Acesso negado.'), findsOneWidget);
    expect(find.textContaining('Sem conexão'), findsNothing);
    repo.erro = null;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Olá, João!'), findsOneWidget);
  });
  for (final tipo in ['cidadao', 'empresa', 'administrador']) {
    for (final escala in [1.3, 1.5]) {
      testWidgets('painel de $tipo em 320 px com fonte $escala', (
        tester,
      ) async {
        configurarTelaCompacta(tester, escala);
        await _abrir(tester, tipo);
        if (tipo == 'cidadao') {
          final saldo = find.text('R\$ 18,50');
          expect(tester.getSize(saldo).height, lessThan(60));
          expect(
            tester.getTopLeft(find.text('EcoPoints')).dy,
            greaterThan(tester.getBottomLeft(saldo).dy),
          );
        } else if (tipo == 'empresa') {
          expect(find.text('R\$ 320,00'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Links Rápidos'),
            380,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('31/08/2026'), findsWidgets);
        } else {
          expect(
            tester.getTopLeft(find.text('Solicitações')).dy,
            greaterThan(tester.getBottomLeft(find.text('Total processado')).dy),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('cidadão visualiza pontos, missão e tier', (tester) async {
    await _abrir(tester, 'cidadao');

    expect(find.text('Bem-vindo de volta,'), findsOneWidget);
    expect(find.text('Olá, João!'), findsOneWidget);
    expect(find.text('Saldo disponível'), findsOneWidget);
    expect(find.text('EcoPoints'), findsOneWidget);
    expect(find.text('Sacar via Pix'), findsOneWidget);
    expect(find.text('Coleta\nem casa'), findsOneWidget);
    expect(find.text('Pontos\npróximos'), findsOneWidget);
    expect(find.text('MISSÃO ATUAL'), findsOneWidget);
    expect(find.text('Início'), findsOneWidget);
    expect(find.text('Pedidos'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Últimos incentivos'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('10 concluídos'), findsOneWidget);
    expect(find.text('Ver todos (4)'), findsOneWidget);
  });

  testWidgets('empresa visualiza desempenho e impacto', (tester) async {
    await _abrir(tester, 'empresa');

    expect(find.text('Resumo do mês'), findsOneWidget);
    expect(find.text('Agosto está movimentado'), findsOneWidget);
    expect(find.text('Desempenho e impacto'), findsOneWidget);
    expect(find.text('Peso processado por mês'), findsOneWidget);
    expect(find.text('EM PROCESSAMENTO'), findsNWidgets(2));
    expect(find.byTooltip('Dashboard'), findsOneWidget);
    expect(find.byTooltip('Operações'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Ações rápidas')).dy,
      lessThan(tester.getTopLeft(find.text('Desempenho e impacto')).dy),
    );

    final greeting = tester.widget<Text>(find.text('Olá, João!'));
    expect(greeting.style?.fontWeight, FontWeight.w700);
    expect(greeting.style?.letterSpacing, isNull);

    final finishedPill = tester.widget<Text>(find.text('12 Finalizadas'));
    expect(finishedPill.style?.color?.a, greaterThanOrEqualTo(0.85));
    final activePill = tester.widget<Text>(find.text('3 Operações ativas'));
    expect(activePill.style?.color?.a, greaterThanOrEqualTo(0.85));

    await tester.scrollUntilVisible(
      find.text('Ações rápidas'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ações rápidas'), findsOneWidget);
    expect(find.text('Pontos de Coleta'), findsOneWidget);
    expect(find.text('Seu plano'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Links Rápidos'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Criar Conta'), findsNothing);
    expect(find.text('ECOTECH'), findsNothing);
  });

  testWidgets('administrador visualiza panorama do sistema', (tester) async {
    await _abrir(tester, 'administrador');

    expect(find.text('Total processado'), findsOneWidget);
    expect(find.text('Receita EcoTech'), findsOneWidget);
    expect(find.text('Últimas solicitações do sistema'), findsOneWidget);
  });
}
