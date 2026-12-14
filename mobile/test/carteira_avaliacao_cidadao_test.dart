import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/dashboard/dashboard_data.dart';
import 'package:ecotech_mobile/data/finance/finance_data.dart';
import 'package:ecotech_mobile/data/finance/pix_favorites_storage.dart';
import 'package:ecotech_mobile/features/citizen/widgets/company_rating_sheet.dart';
import 'package:ecotech_mobile/features/finance/carteira_screen.dart';
import 'package:ecotech_mobile/features/finance/finance_controller.dart';
import 'package:ecotech_mobile/features/finance/widgets/wallet_balance_card.dart';
import 'package:ecotech_mobile/features/finance/widgets/withdrawal_form.dart';
import 'package:ecotech_mobile/shared/widgets/reward_celebration_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/tela_compacta.dart';

class _InMemoryPixFavoritesStorage extends PixFavoritesStorage {
  _InMemoryPixFavoritesStorage([List<PixFavoriteKey> initial = const []])
    : _items = List<PixFavoriteKey>.from(initial);

  List<PixFavoriteKey> _items;

  @override
  Future<List<PixFavoriteKey>> listar() async => List.unmodifiable(_items);

  @override
  Future<List<PixFavoriteKey>> salvar(PixFavoriteKey chave) async {
    _items = [
      chave,
      ..._items.where(
        (e) => e.chave.toLowerCase() != chave.chave.toLowerCase(),
      ),
    ];
    return List.unmodifiable(_items);
  }

  @override
  Future<List<PixFavoriteKey>> remover(String chave) async {
    _items = _items
        .where((e) => e.chave.toLowerCase() != chave.toLowerCase())
        .toList();
    return List.unmodifiable(_items);
  }
}

const _carteiraDetalhadaFixture = CarteiraData(
  saldo: 85.50,
  saldoPendente: 42.00,
  pontos: 8550,
  pontosPorReal: 100,
  metodos: [
    MetodoSaqueData(id: 'Pix', nome: 'Pix'),
    MetodoSaqueData(id: 'Transferencia', nome: 'Transferência'),
  ],
  titular: TitularData(nome: 'Maria Silva', cpf: '', email: ''),
  saques: [],
  extratoDisponivel: [
    ExtratoItemData(
      solicitacaoId: 'sol-disp-01',
      empresa: 'Recicla Cariri',
      valor: 85.50,
      data: '2026-12-06',
      status: 'disponivel',
      tipoColeta: 'domiciliar',
      descricao: 'Notebook Dell',
      linhaTempo: [
        EventoRepasse(
          tipo: 'CREDITO_PENDENTE',
          data: '2026-12-05T09:00:00',
          valor: 85.50,
        ),
        EventoRepasse(
          tipo: 'LIBERACAO_REPASSE',
          data: '2026-12-06T17:45:00',
          valor: 85.50,
        ),
      ],
    ),
  ],
  extratoPendente: [
    ExtratoItemData(
      solicitacaoId: 'sol-pend-02',
      empresa: 'EcoPonto Juazeiro',
      valor: 42.00,
      data: '2026-12-07',
      status: 'pendente',
      tipoColeta: 'entrega_ponto',
      descricao: 'Monitor 24"',
      linhaTempo: [
        EventoRepasse(
          tipo: 'CREDITO_PENDENTE',
          data: '2026-12-07T08:30:00',
          valor: 42,
        ),
      ],
    ),
  ],
);

SolicitacaoDetalhesData _detalhesFixture({
  String tipoColeta = 'domiciliar',
  bool podeAvaliar = true,
  AvaliacaoEmpresaData? avaliacaoEmpresa,
}) => SolicitacaoDetalhesData(
  id: 'sol-abc-123',
  estado: 'Reciclado',
  pesoEstimadoKg: 4.5,
  pesoConfirmadoKg: 4.2,
  pesoOrigem: 'confirmado',
  quantidadeItens: 1,
  pesoInformadoCidadao: true,
  empresa: 'Recicla Cariri',
  tipoColeta: tipoColeta,
  itens: const [],
  fotos: const [],
  historico: const [],
  podeAvaliarEmpresa: podeAvaliar,
  avaliacaoEmpresa: avaliacaoEmpresa,
);

void main() {
  group('saldo da carteira', () {
    setUpAll(carregarFonteDoApp);
    for (final escala in [1.3, 1.5]) {
      testWidgets(
        'separa toques e preserva o valor em 320 px com fonte $escala',
        (tester) async {
          configurarTelaCompacta(tester, escala);
          final toques = <String>[];
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: WalletBalanceCard(
                    CarteiraData.fromJson({
                      'saldo': 1234567.89,
                      'ecopoints': 3200,
                    }),
                    showDetailsHint: true,
                    onTapBalance: () => toques.add('extrato'),
                    onTapEcoPoints: () => toques.add('pontos'),
                    onWithdraw: () => toques.add('saque'),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final valor = find.text('R\$ 1.234.567,89');
          expect(tester.getTopRight(valor).dx, lessThanOrEqualTo(282));
          await tester.tap(find.text('3.200 EcoPoints'));
          await tester.tap(find.text('Extrato'));
          await tester.tap(find.text('Solicitar saque'));
          await tester.pumpAndSettle();
          expect(toques, ['pontos', 'extrato', 'saque']);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets(
    'carteira abre detalhamento clicavel de saldo disponivel e saldo pendente',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            carteiraProvider.overrideWith(
              (ref) async => _carteiraDetalhadaFixture,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const CarteiraScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('carteira_card_saldo_disponivel')));
      await tester.pumpAndSettle();
      expect(find.text('Saldo disponível'), findsWidgets);
      expect(find.textContaining('Recicla Cariri'), findsOneWidget);
      expect(find.text('Repasse liberado'), findsOneWidget);
      expect(find.textContaining('06/12/2026 17:45'), findsOneWidget);
      expect(find.text('Aguardando repasse'), findsNothing);

      Navigator.of(tester.element(find.textContaining('Recicla Cariri'))).pop();
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('carteira_banner_saldo_pendente')),
      );
      await tester.tap(find.byKey(const Key('carteira_banner_saldo_pendente')));
      await tester.pumpAndSettle();
      expect(find.text('Saldo pendente de repasse'), findsOneWidget);
      expect(find.textContaining('EcoPonto Juazeiro'), findsOneWidget);
      expect(find.text('Crédito calculado'), findsOneWidget);
      expect(find.text('Aguardando repasse'), findsOneWidget);
      expect(find.text('Repasse liberado'), findsNothing);
    },
  );

  testWidgets(
    'saque Pix permite selecionar tipo de chave, salvar favorita e reutilizar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _InMemoryPixFavoritesStorage();
      WithdrawalRequest? submitted;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: WithdrawalForm(
              wallet: _carteiraDetalhadaFixture,
              favoritesStorage: storage,
              onContinue: (req) => submitted = req,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pix_tipo_cpf')), findsOneWidget);
      expect(find.byKey(const Key('pix_tipo_email')), findsOneWidget);
      expect(find.byKey(const Key('pix_colar_btn')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('pix_tipo_email')));
      await tester.tap(find.byKey(const Key('pix_tipo_email')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('pix_input_email')),
        'maria@ecotech.com',
      );
      await tester.ensureVisible(
        find.byKey(const Key('pix_salvar_favorita_check')),
      );
      await tester.tap(find.byKey(const Key('pix_salvar_favorita_check')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Revisar saque'));
      await tester.pumpAndSettle();

      expect(submitted?.tipoChavePix, 'email');
      expect(submitted?.chavePix, 'maria@ecotech.com');
      final salvas = await storage.listar();
      expect(salvas.length, 1);
      expect(salvas.first.chave, 'maria@ecotech.com');
      expect(find.textContaining('E-mail: maria@ecotech.com'), findsOneWidget);
    },
  );

  testWidgets('pop-up celebratorio valida elegibilidade e exibe recompensa', (
    tester,
  ) async {
    final recente = EntregaResumo(
      id: 'ent-1',
      valor: 45.0,
      empresa: 'Recicla Cariri',
      data: '2026-12-06',
      status: 'Finalizado',
    );
    final antiga = EntregaResumo(
      id: 'ent-2',
      valor: 45.0,
      empresa: 'Recicla Cariri',
      data: '2026-04-12',
      status: 'Finalizado',
    );
    final agora = DateTime(2026, 12, 7);
    expect(entregaElegivelParaCelebracao(recente, agora: agora), isTrue);
    expect(entregaElegivelParaCelebracao(antiga, agora: agora), isFalse);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () =>
                  showRewardCelebrationDialog(context, entrega: recente),
              child: const Text('Celebrar'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Celebrar'));
    await tester.pumpAndSettle();

    expect(find.text('Recompensa recebida!'), findsOneWidget);
    expect(find.textContaining('Recicla Cariri'), findsOneWidget);
    expect(
      find.byKey(const Key('recompensa_ver_carteira_btn')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('recompensa_continuar_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Recompensa recebida!'), findsNothing);
  });

  testWidgets(
    'avaliacao da empresa diferencia criterios por modalidade e envia payload',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      expect(
        criteriosPorModalidade('domiciliar').map((c) => c.$2),
        contains('Pontualidade na retirada em casa'),
      );
      expect(
        criteriosPorModalidade('entrega_ponto').map((c) => c.$2),
        contains('Organização do ponto de coleta'),
      );

      CompanyRatingPayload? result;
      final dadosPonto = _detalhesFixture(tipoColeta: 'entrega_ponto');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: CompanyRatingCard(
                dados: dadosPonto,
                enviando: false,
                onAvaliar: () async {
                  result = await showCompanyRatingSheet(
                    context,
                    empresaNome: dadosPonto.empresa ?? 'Empresa',
                    tipoColeta: dadosPonto.tipoColeta,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Como foi a entrega no ponto?'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('solicitacao_abrir_avaliacao_btn')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Avalie a entrega no ponto'), findsOneWidget);
      expect(find.text('Organização do ponto de coleta'), findsOneWidget);

      await tester.tap(find.byKey(const Key('avaliacao_estrela_geral_4')));
      await tester.enterText(
        find.byKey(const Key('avaliacao_comentario_input')),
        'Ponto organizado e rapido',
      );
      await tester.ensureVisible(find.byKey(const Key('avaliacao_enviar_btn')));
      await tester.tap(find.byKey(const Key('avaliacao_enviar_btn')));
      await tester.pumpAndSettle();

      expect(result?.nota, 4);
      expect(result?.comentario, 'Ponto organizado e rapido');
      expect(result?.criterios.containsKey('organizacao_ponto'), isTrue);

      final dadosAvaliados = _detalhesFixture(
        tipoColeta: 'domiciliar',
        podeAvaliar: false,
        avaliacaoEmpresa: const AvaliacaoEmpresaData(
          id: 'av-1',
          nota: 5,
          tipoColeta: 'domiciliar',
          criterios: {'pontualidade': 5},
          comentario: 'Coletor super pontual!',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: CompanyRatingCard(
              dados: dadosAvaliados,
              enviando: false,
              onAvaliar: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SUA AVALIAÇÃO'), findsOneWidget);
      expect(find.text('"Coletor super pontual!"'), findsOneWidget);
    },
  );
}
