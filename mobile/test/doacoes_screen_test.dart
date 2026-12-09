import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/finance/doacao_data.dart';
import 'package:ecotech_mobile/data/finance/finance_repository.dart';
import 'package:ecotech_mobile/features/finance/doacoes_screen.dart';
import 'package:ecotech_mobile/features/finance/finance_controller.dart';

class _FakeFinanceRepo extends FinanceRepository {
  double saldo = 80.0;
  double comunidade = 120.0;
  double meuTotal = 0.0;
  final List<DoacaoData> historico = [];

  PainelDoacoesData _painel() => PainelDoacoesData(
    saldoDisponivel: saldo,
    valorMinimo: 1.0,
    regraBonus: '+5 EcoPoints a cada R\$ 1,00 doado',
    resumo: DoacaoResumoData(
      meuTotalDoado: meuTotal,
      minhasDoacoes: historico.length,
      totalComunidade: comunidade,
      totalDoacoesComunidade: 4 + historico.length,
    ),
    causas: [
      CausaDoacaoData(
        codigo: 'inclusao_digital',
        titulo: 'Inclusão Digital em Escolas Públicas',
        organizacao: 'Rede Conecta Escola',
        descricao: 'Apoia laboratórios de informática.',
        icone: 'laptop',
        totalArrecadado: comunidade,
        totalDoacoes: 4 + historico.length,
        meuTotal: meuTotal,
      ),
    ],
    historico: List.unmodifiable(historico),
  );

  @override
  Future<PainelDoacoesData> buscarDoacoes() async => _painel();

  @override
  Future<DoacaoResultadoData> realizarDoacao({
    required String causa,
    required double valor,
    required String idCliente,
  }) async {
    saldo -= valor;
    comunidade += valor;
    meuTotal += valor;
    final doacao = DoacaoData(
      id: 'DOA-ABC12345',
      protocolo: 'DOA-ABC12345',
      causaCodigo: causa,
      causaTitulo: 'Inclusão Digital em Escolas Públicas',
      organizacao: 'Rede Conecta Escola',
      valor: valor,
      ecopointsBonus: (valor * 5).round(),
      origem: 'carteira',
      status: 'confirmada',
      criadoEm: '2026-12-08T15:00:00Z',
    );
    historico.insert(0, doacao);
    return DoacaoResultadoData(
      doacao: doacao,
      mensagem: 'Doação confirmada!',
      painel: _painel(),
      repetido: false,
    );
  }
}

void main() {
  testWidgets(
    'tela de doações realiza doação a partir de R\$ 1 e exibe comprovante com EcoPoints',
    (tester) async {
      final repo = _FakeFinanceRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [financeRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const DoacoesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('R\$ 80,00'), findsOneWidget);
      expect(find.text('Inclusão Digital em Escolas Públicas'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('btn_doar_inclusao_digital')),
      );
      await tester.tap(find.byKey(const Key('btn_doar_inclusao_digital')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('doacao_input_valor')),
        '5,00',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Você receberá +25 EcoPoints de bônus'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('doacao_btn_confirmar')));
      await tester.pumpAndSettle();

      expect(find.text('Doação confirmada!'), findsOneWidget);
      expect(find.text('Protocolo: DOA-ABC12345'), findsOneWidget);
      expect(
        find.text('+25 EcoPoints creditados como bônus'),
        findsOneWidget,
      );
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();

      expect(find.text('R\$ 75,00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
