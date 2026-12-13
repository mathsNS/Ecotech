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
  bool _ativo = false;

  @override
  Future<GamificacaoPainel> build() {
    _ativo = true;
    ref.onDispose(() => _ativo = false);
    return ref.watch(gamificacaoRepositoryProvider).obterPainel();
  }

  Future<void> recarregar() async {
    state = const AsyncLoading();
    final resultado = await AsyncValue.guard(
      () => ref.read(gamificacaoRepositoryProvider).obterPainel(),
    );
    if (_ativo) state = resultado;
  }

  void _sincronizarOutrosPaineis() {
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(carteiraProvider);
  }

  Future<GamificacaoAcaoResult> fazerCheckin() async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .fazerCheckin();
    if (!_ativo) return resultado;
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }

  Future<GamificacaoAcaoResult> resgatarMissao(String codigo) async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .resgatarMissao(codigo);
    if (!_ativo) return resultado;
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }

  Future<GamificacaoAcaoResult> resgatarRecompensa(String codigo) async {
    final resultado = await ref
        .read(gamificacaoRepositoryProvider)
        .resgatarRecompensa(codigo);
    if (!_ativo) return resultado;
    state = AsyncData(resultado.painel);
    _sincronizarOutrosPaineis();
    return resultado;
  }
}
