import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/finance/finance_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_states.dart';
import '../auth/auth_controller.dart';
import '../citizen/widgets/citizen_navigation.dart';
import '../dashboard/dashboard_header.dart';
import 'finance_controller.dart';
import 'saque_screen.dart';
import 'widgets/wallet_balance_card.dart';
import 'widgets/withdrawal_receipt.dart';

class CarteiraScreen extends ConsumerWidget {
  const CarteiraScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(carteiraProvider);
    final nome =
        ref.watch(authControllerProvider).valueOrNull?.nome ?? 'EcoTech';
    final horizontal = ((MediaQuery.sizeOf(context).width - 576) / 2).clamp(
      16.0,
      double.infinity,
    );
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: EcoTechDashboardHeader(name: nome),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => AppErrorState(
            error: error,
            onRetry: () => ref.invalidate(carteiraProvider),
          ),
          data: (carteira) {
            final concluidos = carteira.saques
                .where(
                  (s) =>
                      s.status.toLowerCase() == 'finalizado' ||
                      s.status.toLowerCase() == 'pago',
                )
                .toList();
            final pendentes = carteira.saques
                .where(
                  (s) =>
                      s.status.toLowerCase() != 'finalizado' &&
                      s.status.toLowerCase() != 'pago' &&
                      s.status.toLowerCase() != 'cancelado' &&
                      s.status.toLowerCase() != 'estornado',
                )
                .toList();
            final totalConcluido = concluidos.fold<double>(
              0,
              (soma, item) => soma + item.valor,
            );
            final totalPendente = pendentes.fold<double>(
              0,
              (soma, item) => soma + item.valor,
            );

            return RefreshIndicator(
              onRefresh: () => ref.refresh(carteiraProvider.future),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  const Text(
                    'Minha Carteira',
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Toque nos cards de saldo para ver os pedidos que compõem cada valor.',
                    style: TextStyle(fontSize: 13.5, color: AppColors.textLight),
                  ),
                  const SizedBox(height: 18),
                  WalletBalanceCard(
                    carteira,
                    showDetailsHint: true,
                    balanceTapKey: const Key('carteira_card_saldo_disponivel'),
                    onTapEcoPoints: () => context.push('/gamificacao'),
                    onTapBalance: () => _abrirDetalhamentoSaldo(
                      context,
                      titulo: 'Saldo disponível',
                      subtitulo:
                          'Créditos já liberados para saque via Pix ou transferência.',
                      totalValor: carteira.saldo,
                      itens: carteira.extratoDisponivel,
                      saquesRelacionados: concluidos,
                      vazio:
                          'Seus créditos liberados de descartes aparecerão detalhados aqui.',
                    ),
                    onWithdraw: carteira.saldo <= 0 || carteira.metodos.isEmpty
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SaqueScreen(wallet: carteira),
                            ),
                          ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ResumoCarteiraTile(
                          key: const Key('carteira_tile_concluidos'),
                          icon: LucideIcons.circleCheck,
                          iconBg: AppColors.successSoft,
                          iconFg: AppColors.successText,
                          label: 'Concluídos',
                          valor: '${concluidos.length}',
                          detalhe: 'Total: ${AppFormatters.moeda(totalConcluido)}',
                          onTap: () => _abrirDetalhamentoSaldo(
                            context,
                            titulo: 'Créditos e saques concluídos',
                            subtitulo:
                                'Descartes finalizados com valor liberado e saques pagos.',
                            totalValor: totalConcluido > 0
                                ? totalConcluido
                                : carteira.saldo,
                            itens: carteira.extratoDisponivel,
                            saquesRelacionados: concluidos,
                            vazio:
                                'Nenhum crédito ou saque concluído até o momento.',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ResumoCarteiraTile(
                          key: const Key('carteira_tile_pendentes'),
                          icon: LucideIcons.clock,
                          iconBg: AppColors.warningSoft,
                          iconFg: AppColors.warningText,
                          label: 'Pendentes',
                          valor: '${pendentes.length}',
                          detalhe: 'Total: ${AppFormatters.moeda(totalPendente)}',
                          onTap: () => _abrirDetalhamentoSaldo(
                            context,
                            titulo: 'Valores pendentes',
                            subtitulo:
                                'Descartes aguardando repasse da empresa e saques em análise.',
                            totalValor: carteira.saldoPendente + totalPendente,
                            itens: carteira.extratoPendente,
                            saquesRelacionados: pendentes,
                            vazio:
                                'Você não possui valores ou saques pendentes no momento.',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: AppShadows.subtle,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        key: const Key('carteira_btn_doacoes'),
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => context.push('/doacoes'),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.heartHandshake,
                                size: 20,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Doar para uma causa',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'A partir de R\$ 1,00 · ganhe +5 EcoPoints por real doado',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                LucideIcons.chevronRight,
                                size: 17,
                                color: AppColors.textLight,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (carteira.saldoPendente > 0) ...[
                    AppTapScale(
                      key: const Key('carteira_banner_saldo_pendente'),
                      scale: 0.985,
                      onTap: () => _abrirDetalhamentoSaldo(
                        context,
                        titulo: 'Saldo pendente de repasse',
                        subtitulo:
                            'Pedidos finalizados aguardando liquidação da empresa parceira.',
                        totalValor: carteira.saldoPendente,
                        itens: carteira.extratoPendente,
                        saquesRelacionados: const [],
                        vazio: 'Nenhum repasse pendente encontrado.',
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningSoft,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: AppShadows.subtle,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.hourglass,
                              size: 18,
                              color: AppColors.warningText,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Saldo pendente de repasse: ${AppFormatters.moeda(carteira.saldoPendente)} · toque para ver os pedidos',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.warningText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Icon(
                              LucideIcons.chevronRight,
                              size: 16,
                              color: AppColors.warningText,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Modo demonstrativo: os pedidos são registrados, sem transferência real de dinheiro.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Histórico de saques',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      if (carteira.saques.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondary,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${carteira.saques.length} ${carteira.saques.length == 1 ? 'registro' : 'registros'}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (carteira.saques.isEmpty)
                    const AppEmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: 'Nenhum saque solicitado até o momento.',
                    )
                  else
                    ...carteira.saques.map(_SaqueTile.new),
                  ],
                ),
              ),
            );
          },
        ),
        bottomNavigationBar: const CitizenNavigation(selectedIndex: 2),
      ),
    );
  }
  Future<void> _abrirDetalhamentoSaldo(
    BuildContext context, {
    required String titulo,
    required String subtitulo,
    required double totalValor,
    required List<ExtratoItemData> itens,
    required List<SaqueData> saquesRelacionados,
    required String vazio,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitulo,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textLight,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: AppShadows.subtle,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Total neste grupo',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppFormatters.moeda(totalValor),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: itens.isEmpty && saquesRelacionados.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          vazio,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.textLight),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          if (itens.isNotEmpty) ...[
                            const Text(
                              'PEDIDOS DE DESCARTE',
                              style: AppTextStyles.sectionEyebrow,
                            ),
                            const SizedBox(height: 8),
                            for (final item in itens)
                              AppTapScale(
                                onTap: item.solicitacaoId.isEmpty
                                    ? null
                                    : () {
                                        Navigator.pop(sheetCtx);
                                        context.push(
                                          '/solicitacoes/${item.solicitacaoId}',
                                        );
                                      },
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: AppColors.canvas,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: AppShadows.subtle,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.empresa,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: AppColors.textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${item.status} · ${AppFormatters.dataTexto(item.data)}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '+ ${AppFormatters.moeda(item.valor)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      if (item.solicitacaoId.isNotEmpty) ...[
                                        const SizedBox(width: 4),
                                        const Icon(
                                          LucideIcons.chevronRight,
                                          size: 16,
                                          color: AppColors.textMuted,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          if (saquesRelacionados.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'SAQUES',
                              style: AppTextStyles.sectionEyebrow,
                            ),
                            const SizedBox(height: 8),
                            for (final saque in saquesRelacionados)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                  color: AppColors.canvas,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: AppShadows.subtle,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            saque.metodo == 'Transferencia'
                                                ? 'Transferência'
                                                : saque.metodo,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: AppColors.textDark,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${saque.status} · ${AppFormatters.dataHoraTexto(saque.dataHora)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.moeda(saque.valor),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.pop(sheetCtx),
                child: const Text('Fechar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ResumoCarteiraTile extends StatelessWidget {
  const _ResumoCarteiraTile({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.label,
    required this.valor,
    required this.detalhe,
    this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String label;
  final String valor;
  final String detalhe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: onTap,
    scale: 0.97,
    child: AppSectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: iconFg),
              ),
              const Spacer(),
              const Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textLight,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detalhe,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    ),
  );
}

class _SaqueTile extends StatelessWidget {
  const _SaqueTile(this.saque);

  final SaqueData saque;

  @override
  Widget build(BuildContext context) {
    final ehPix = saque.metodo.toLowerCase().contains('pix');
    return AppSectionCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  ehPix ? Icons.pix : Icons.account_balance_outlined,
                  color: AppColors.primaryDark,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppFormatters.moeda(saque.valor),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      saque.metodo == 'Transferencia'
                          ? 'Transferência'
                          : saque.metodo,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusSaque(saque.status),
            ],
          ),
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.schedule_outlined,
                size: 14,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  AppFormatters.dataHoraTexto(saque.dataHora),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textLight,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.receipt_long_outlined, size: 17),
                label: const Text('Ver registro'),
                onPressed: () => _abrirReciboSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _abrirReciboSheet(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WithdrawalReceipt(saque),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Fechar'),
                ),
              ],
            ),
          ),
        ),
      );
}

class _StatusSaque extends StatelessWidget {
  const _StatusSaque(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();
    final cancelado = lower == 'cancelado';
    final finalizado = lower == 'finalizado';
    final fg = cancelado
        ? AppColors.errorText
        : finalizado
        ? AppColors.successText
        : AppColors.warningText;
    final bg = cancelado
        ? AppColors.errorSoft
        : finalizado
        ? AppColors.successSoft
        : AppColors.warningSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        status.isEmpty ? 'Pendente' : status,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
