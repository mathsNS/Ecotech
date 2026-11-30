import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/finance/finance_data.dart';
import '../../shared/widgets/app_back_button.dart';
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
                padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 36),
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
                    'Acompanhe seu saldo disponível, EcoPoints e pedidos de saque.',
                    style: TextStyle(fontSize: 13.5, color: AppColors.textLight),
                  ),
                  const SizedBox(height: 18),
                  WalletBalanceCard(carteira),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: carteira.saldo <= 0 || carteira.metodos.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SaqueScreen(wallet: carteira),
                              ),
                            ),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Solicitar saque'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ResumoCarteiraTile(
                          icon: Icons.check_circle_outline_rounded,
                          iconBg: AppColors.successSoft,
                          iconFg: AppColors.successText,
                          label: 'Concluídos',
                          valor: '${concluidos.length}',
                          detalhe: 'Total: ${AppFormatters.moeda(totalConcluido)}',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ResumoCarteiraTile(
                          icon: Icons.schedule_outlined,
                          iconBg: AppColors.warningSoft,
                          iconFg: AppColors.warningText,
                          label: 'Pendentes',
                          valor: '${pendentes.length}',
                          detalhe: 'Total: ${AppFormatters.moeda(totalPendente)}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (carteira.saldoPendente > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warningSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.hourglass_bottom_rounded,
                            size: 18,
                            color: AppColors.warningText,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Saldo pendente de repasse: ${AppFormatters.moeda(carteira.saldoPendente)} (liberado após liquidação da empresa).',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.warningText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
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
}

class _ResumoCarteiraTile extends StatelessWidget {
  const _ResumoCarteiraTile({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.label,
    required this.valor,
    required this.detalhe,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String label;
  final String valor;
  final String detalhe;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: iconFg),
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
