import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecotech_mobile/core/api/api_client.dart';
import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/gamification/gamificacao_data.dart';
import 'package:ecotech_mobile/data/gamification/gamificacao_repository.dart';
import 'package:ecotech_mobile/features/gamification/gamificacao_controller.dart';
import 'package:ecotech_mobile/features/gamification/gamificacao_screen.dart';

import 'helpers/tela_compacta.dart';

class _FakeGamificacaoRepository extends GamificacaoRepository {
  _FakeGamificacaoRepository() : super(ApiClient());

  int saldo = 450;
  int acumulados = 450;
  int gastos = 0;
  bool checkinHoje = false;
  int streak = 0;
  bool missaoResgatada = false;
  final List<GamificacaoResgate> resgates = [];

  GamificacaoPainel _painel() => GamificacaoPainel(
    resumo: GamificacaoResumo(
      saldoEcopoints: saldo,
      ecopointsAcumulados: acumulados,
      ecopointsGastos: gastos,
      pesoTotalKg: 6.4,
      co2EvitadoKg: 12.8,
      totalDescartes: 2,
      missoesProntas: missaoResgatada ? 0 : 1,
    ),
    tier: const GamificacaoTierInfo(
      nome: 'Prata',
      multiplicador: 1.15,
      minimo: 300,
      proximoNome: 'Ouro',
      proximoMeta: 600,
      faltamPontos: 150,
      progressoPct: 50,
      niveis: [
        GamificacaoNivel(
          nome: 'Bronze',
          minimo: 0,
          multiplicador: 1.0,
          alcancado: true,
          atual: false,
        ),
        GamificacaoNivel(
          nome: 'Prata',
          minimo: 300,
          alcancadoEm: '2026-11-12T15:30:00',
          pontosAoAlcancar: 350,
          multiplicador: 1.15,
          alcancado: true,
          atual: true,
        ),
        GamificacaoNivel(
          nome: 'Ouro',
          minimo: 600,
          multiplicador: 1.3,
          alcancado: false,
          atual: false,
        ),
        GamificacaoNivel(
          nome: 'Platina',
          minimo: 1200,
          multiplicador: 1.5,
          alcancado: false,
          atual: false,
        ),
      ],
    ),
    checkin: GamificacaoCheckin(
      jaFezHoje: checkinHoje,
      dataHoje: '2026-12-08',
      streakAtual: streak,
      proximoDia: streak + 1,
      recompensaHojeBase: 10,
      recompensaHojeTotal: 12,
      maiorStreak: streak,
      dias: List.generate(
        7,
        (i) => GamificacaoDiaCheckin(
          dia: i + 1,
          pontosBase: 10 + i * 5,
          pontosTotal: 12 + i * 6,
          concluido: checkinHoje && i == 0,
          atual: i == 0,
        ),
      ),
    ),
    missoes: [
      GamificacaoMissao(
        codigo: 'primeiro_descarte',
        titulo: 'Primeiro descarte concluído',
        descricao: 'Finalize sua primeira solicitação de descarte.',
        atual: 1,
        meta: 1,
        unidade: 'descarte',
        progressoPct: 100,
        recompensaBase: 80,
        recompensaTotal: 92,
        status: missaoResgatada ? 'resgatada' : 'pronta_para_resgate',
      ),
    ],
    conquistas: const [
      GamificacaoConquista(
        codigo: 'primeiro_passo',
        titulo: 'Primeiro Passo',
        descricao: 'Concluiu o primeiro descarte.',
        icone: 'leaf',
        desbloqueada: true,
        exclusiva: false,
      ),
      GamificacaoConquista(
        codigo: 'selo_embaixador_verde',
        titulo: 'Embaixador Verde',
        descricao: 'Selo exclusivo da loja.',
        icone: 'gem',
        desbloqueada: false,
        exclusiva: true,
      ),
    ],
    recompensas: [
      GamificacaoRecompensa(
        codigo: 'plantio_arvore_nativa',
        titulo: 'Plantio de 1 Árvore Nativa',
        descricao: 'Plante uma muda nativa em projeto parceiro.',
        categoria: 'impacto',
        custoEcopoints: 300,
        unica: false,
        jaResgatadaUnica: false,
        podeResgatar: saldo >= 300,
      ),
    ],
    resgates: List.unmodifiable(resgates),
    ranking: const GamificacaoRanking(
      periodoLabel: 'Dezembro / 2026',
      minhaPosicao: 1,
      totalParticipantes: 12,
      itens: [
        GamificacaoRankingItem(
          posicao: 1,
          nome: 'João S.',
          tier: 'Prata',
          pontosAcumulados: 450,
          pesoKg: 6.4,
          descartes: 2,
          ehVoce: true,
        ),
      ],
    ),
  );

  @override
  Future<GamificacaoPainel> obterPainel() async => _painel();

  @override
  Future<GamificacaoAcaoResult> fazerCheckin() async {
    checkinHoje = true;
    streak = 1;
    saldo += 12;
    acumulados += 12;
    return GamificacaoAcaoResult(
      mensagem: 'Check-in dia 1 concluído! +12 EcoPoints creditados.',
      painel: _painel(),
    );
  }

  @override
  Future<GamificacaoAcaoResult> resgatarMissao(String codigo) async {
    missaoResgatada = true;
    saldo += 92;
    acumulados += 92;
    return GamificacaoAcaoResult(
      mensagem: 'Missão resgatada! +92 EcoPoints.',
      painel: _painel(),
    );
  }

  @override
  Future<GamificacaoAcaoResult> resgatarRecompensa(String codigo) async {
    saldo -= 300;
    gastos += 300;
    final resg = const GamificacaoResgate(
      id: 'resg-1',
      recompensaCodigo: 'plantio_arvore_nativa',
      recompensaTitulo: 'Plantio de 1 Árvore Nativa',
      categoria: 'impacto',
      custoEcopoints: 300,
      codigoVoucher: 'ECO-ARVORE-123ABC',
      status: 'ativo',
      criadoEm: '2026-12-08T14:30:00Z',
    );
    resgates.add(resg);
    return GamificacaoAcaoResult(
      mensagem: 'Recompensa resgatada!',
      painel: _painel(),
      resgate: resg,
    );
  }
}

void main() {
  setUpAll(carregarFonteDoApp);

  testWidgets('histórico separa pontos de resgate e nível em tela compacta', (
    tester,
  ) async {
    configurarTelaCompacta(tester, 1.5);
    final repo = _FakeGamificacaoRepository()
      ..saldo = 150
      ..gastos = 300;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [gamificacaoRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const GamificacaoScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Histórico de níveis'));
    await tester.tap(find.text('Histórico de níveis'));
    await tester.pumpAndSettle();
    expect(find.text('Prata · atual'), findsOneWidget);
    expect(find.textContaining('12/11/2026 15:30'), findsOneWidget);
    expect(find.text('450 pts'), findsOneWidget);
    expect(find.text('300 pts'), findsOneWidget);
    expect(find.text('150 pts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'check-in concluído após fechar a tela não usa o provider descartado',
    () async {
      final container = ProviderContainer(
        overrides: [
          gamificacaoRepositoryProvider.overrideWithValue(
            _FakeGamificacaoRepository(),
          ),
        ],
      );
      container.listen(gamificacaoControllerProvider, (_, _) {});
      await container.read(gamificacaoControllerProvider.future);
      final acao = container
          .read(gamificacaoControllerProvider.notifier)
          .fazerCheckin();
      container.dispose();

      expect((await acao).painel.checkin.jaFezHoje, isTrue);
    },
  );

  testWidgets(
    'gamificação executa check-in, resgate de missão, troca na loja, selos e ranking',
    (tester) async {
      final repo = _FakeGamificacaoRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [gamificacaoRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const GamificacaoScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('450'), findsOneWidget);
      expect(find.text('Prata · 1,15x'), findsOneWidget);

      // 1) Check-in diário
      await tester.ensureVisible(
        find.byKey(const Key('gamificacao_btn_checkin')),
      );
      await tester.tap(find.byKey(const Key('gamificacao_btn_checkin')));
      await tester.pumpAndSettle();
      expect(find.text('462'), findsOneWidget);

      // 2) Resgatar missão pronta
      await tester.scrollUntilVisible(
        find.byKey(const Key('btn_resgatar_missao_primeiro_descarte')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.byKey(const Key('btn_resgatar_missao_primeiro_descarte')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resgatada'), findsOneWidget);

      // Aguarda o toast flutuante encerrar antes de tocar na aba Loja
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3) Trocar recompensa na aba Loja
      await tester.scrollUntilVisible(
        find.text('Loja'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Loja'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -320));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('btn_trocar_plantio_arvore_nativa')),
      );
      await tester.tap(
        find.byKey(const Key('btn_trocar_plantio_arvore_nativa')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('gamificacao_confirmar_troca')));
      await tester.pumpAndSettle();
      expect(find.text('ECO-ARVORE-123ABC'), findsOneWidget);
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();

      // 4) Aba Selos e aba Ranking
      await tester.scrollUntilVisible(
        find.text('Selos'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Selos'));
      await tester.pumpAndSettle();
      expect(find.text('Primeiro Passo'), findsOneWidget);

      await tester.tap(find.text('Ranking'));
      await tester.pumpAndSettle();
      expect(find.text('João S. (Você)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
