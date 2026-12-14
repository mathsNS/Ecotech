import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../data/gamification/gamificacao_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_states.dart';
import '../../shared/widgets/ecopoints_icon.dart';
import 'gamificacao_controller.dart';
import 'widgets/gamificacao_hero_checkin.dart';
import 'widgets/gamificacao_sections.dart';
import 'widgets/historico_niveis_sheet.dart';

enum _GamificacaoAba { missoes, loja, selos, ranking }

class GamificacaoScreen extends ConsumerStatefulWidget {
  const GamificacaoScreen({super.key});

  @override
  ConsumerState<GamificacaoScreen> createState() => _GamificacaoScreenState();
}

class _GamificacaoScreenState extends ConsumerState<GamificacaoScreen> {
  _GamificacaoAba _aba = _GamificacaoAba.missoes;
  bool _fazendoCheckin = false;
  String? _missaoEmResgate;
  String? _recompensaEmResgate;

  Future<void> _fazerCheckin() async {
    setState(() => _fazendoCheckin = true);
    try {
      final res = await ref
          .read(gamificacaoControllerProvider.notifier)
          .fazerCheckin();
      if (!mounted) return;
      AppToast.show(context, res.mensagem, type: AppToastType.success);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.mensagem, type: AppToastType.error);
    } catch (_) {
      if (!mounted) return;
      AppToast.show(
        context,
        'Não foi possível realizar o check-in agora.',
        type: AppToastType.error,
      );
    } finally {
      if (mounted) setState(() => _fazendoCheckin = false);
    }
  }

  Future<void> _resgatarMissao(GamificacaoMissao missao) async {
    setState(() => _missaoEmResgate = missao.codigo);
    try {
      final res = await ref
          .read(gamificacaoControllerProvider.notifier)
          .resgatarMissao(missao.codigo);
      if (!mounted) return;
      AppToast.show(context, res.mensagem, type: AppToastType.success);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.mensagem, type: AppToastType.error);
    } catch (_) {
      if (!mounted) return;
      AppToast.show(
        context,
        'Não foi possível resgatar esta missão.',
        type: AppToastType.error,
      );
    } finally {
      if (mounted) setState(() => _missaoEmResgate = null);
    }
  }

  Future<void> _confirmarTroca(GamificacaoRecompensa item) async {
    if (_recompensaEmResgate != null) return;
    final confirmado = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Confirmar troca de EcoPoints',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.titulo,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.descricao,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textLight,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.backgroundAlt,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const EcoPointsIcon(size: 18, color: AppColors.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Custo: ${formatarInteiroPtBr(item.custoEcopoints)} EcoPoints · seu saldo Pix e seu Tier não serão alterados.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetCtx, false),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const Key('gamificacao_confirmar_troca'),
                      onPressed: () {
                        if (ModalRoute.of(sheetCtx)?.isCurrent == true) {
                          Navigator.pop(sheetCtx, true);
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      child: const Text('Confirmar troca'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmado != true || !mounted || _recompensaEmResgate != null) return;

    setState(() => _recompensaEmResgate = item.codigo);
    GamificacaoAcaoResult? resultado;
    try {
      resultado = await ref
          .read(gamificacaoControllerProvider.notifier)
          .resgatarRecompensa(item.codigo);
    } on ApiException catch (e) {
      if (mounted) {
        AppToast.show(context, e.mensagem, type: AppToastType.error);
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(
          context,
          'Não foi possível concluir o resgate.',
          type: AppToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _recompensaEmResgate = null);
    }
    if (!mounted || resultado == null) return;
    if (resultado.resgate != null) {
      await _mostrarComprovanteResgate(resultado.resgate!);
    } else {
      AppToast.show(context, resultado.mensagem, type: AppToastType.success);
    }
  }

  Future<void> _mostrarComprovanteResgate(GamificacaoResgate resgate) =>
      showDialog<void>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Row(
            children: [
              Icon(LucideIcons.circleCheck, color: AppColors.primary, size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recompensa resgatada!',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                resgate.recompensaTitulo,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        resgate.codigoVoucher,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar código',
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: resgate.codigoVoucher),
                        );
                        AppToast.show(
                          context,
                          'Código copiado!',
                          type: AppToastType.success,
                        );
                      },
                      icon: const Icon(
                        LucideIcons.copy,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(gamificacaoControllerProvider);

    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'EcoPoints',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: estado.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) => AppErrorState(
            error: erro,
            fallbackMessage: 'Não foi possível carregar a Gamificação.',
            onRetry: () =>
                ref.read(gamificacaoControllerProvider.notifier).recarregar(),
          ),
          data: (painel) => RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () =>
                ref.read(gamificacaoControllerProvider.notifier).recarregar(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GamificacaoHeroCard(
                          resumo: painel.resumo,
                          tier: painel.tier,
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            icon: const Icon(LucideIcons.history, size: 17),
                            label: const Text('Histórico de níveis'),
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              showDragHandle: true,
                              useSafeArea: true,
                              isScrollControlled: true,
                              backgroundColor: AppColors.background,
                              builder: (_) => HistoricoNiveisSheet(
                                resumo: painel.resumo, tier: painel.tier,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        GamificacaoCheckinCard(
                          checkin: painel.checkin,
                          processando: _fazendoCheckin,
                          onCheckin: _fazerCheckin,
                        ),
                        const SizedBox(height: 22),
                        AppPillSegment<_GamificacaoAba>(
                          selected: _aba,
                          onChanged: (nova) => setState(() => _aba = nova),
                          options: [
                            AppSegmentOption(
                              value: _GamificacaoAba.missoes,
                              label: painel.resumo.missoesProntas > 0
                                  ? 'Missões (${painel.resumo.missoesProntas})'
                                  : 'Missões',
                            ),
                            const AppSegmentOption(
                              value: _GamificacaoAba.loja,
                              label: 'Loja',
                            ),
                            const AppSegmentOption(
                              value: _GamificacaoAba.selos,
                              label: 'Selos',
                            ),
                            const AppSegmentOption(
                              value: _GamificacaoAba.ranking,
                              label: 'Ranking',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        switch (_aba) {
                          _GamificacaoAba.missoes => GamificacaoMissoesSection(
                            missoes: painel.missoes,
                            multiplicador: painel.tier.multiplicador,
                            codigoEmProcessamento: _missaoEmResgate,
                            onResgatar: _resgatarMissao,
                          ),
                          _GamificacaoAba.loja => GamificacaoLojaSection(
                            recompensas: painel.recompensas,
                            resgates: painel.resgates,
                            saldoEcopoints: painel.resumo.saldoEcopoints,
                            codigoEmProcessamento: _recompensaEmResgate,
                            onTrocar: _confirmarTroca,
                          ),
                          _GamificacaoAba.selos => GamificacaoConquistasSection(
                            conquistas: painel.conquistas,
                          ),
                          _GamificacaoAba.ranking => GamificacaoRankingSection(
                            ranking: painel.ranking,
                          ),
                        },
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
