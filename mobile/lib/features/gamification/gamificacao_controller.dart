import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/gamification/gamificacao_data.dart';
import '../../data/gamification/gamificacao_repository.dart';
import '../dashboard/dashboard_controller.dart';
import '../finance/finance_controller.dart';

final gamificacaoControllerProvider =
    AutoDisposeAsyncNotifierProvider<GamificacaoController, GamificacaoPainel>(
      GamificacaoController.new,
    );

class GamificacaoController
    extends AutoDisposeAsyncNotifier<GamificacaoPainel> {
  @override
  Future<GamificacaoPainel> build() =>
      ref.watch(gamificacaoRepositoryProvider).obterPainel();

  Future<void> recarregar() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(gamificacaoRepositoryProvider).obterPainel(),
    );
  }

  void _sincronizarOutrosPaineis() {
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(carteiraProvider);
  }

  Future<GamificacaoAcaoResult> fazerCheckin() async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .fazerCheckin();
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }

  Future<GamificacaoAcaoResult> resgatarMissao(String codigo) async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .resgatarMissao(codigo);
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }

  Future<GamificacaoAcaoResult> resgatarRecompensa(String codigo) async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .resgatarRecompensa(codigo);
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }
}
