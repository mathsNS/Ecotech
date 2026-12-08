import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/finance/finance_data.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/ecopoints_icon.dart';

class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard(
    this.wallet, {
    this.showDetailsHint = false,
    this.onTapBalance,
    this.onTapEcoPoints,
    this.onWithdraw,
    this.balanceTapKey,
    super.key,
  });

  final CarteiraData wallet;
  final bool showDetailsHint;
  final VoidCallback? onTapBalance;
  final VoidCallback? onTapEcoPoints;
  final VoidCallback? onWithdraw;
  final Key? balanceTapKey;

  @override
  Widget build(BuildContext context) {
    final saldoHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              LucideIcons.wallet,
              color: Colors.white.withValues(alpha: .88),
              size: 17,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Saldo disponível',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .88),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (showDetailsHint)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Extrato',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: .92),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 15,
                    color: Colors.white.withValues(alpha: .92),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          AppFormatters.moeda(wallet.saldo),
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: Colors.white,
            fontSize: 34,
            height: 1.05,
            letterSpacing: -1.0,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 14),
        Divider(
          height: 1,
          thickness: 1,
          color: Colors.white.withValues(alpha: .16),
        ),
        const SizedBox(height: 12),
        if (onTapEcoPoints == null)
          _ecoPointsRow()
        else
          AppTapScale(
            key: const Key('carteira_ecopoints_tap'),
            onTap: onTapEcoPoints,
            scale: 0.985,
            child: _ecoPointsRow(mostrarSeta: true),
          ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.gradientStart,
            AppColors.gradientMid,
            AppColors.gradientEnd,
          ],
        ),
        boxShadow: AppShadows.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onTapBalance != null)
            AppTapScale(
              key: balanceTapKey,
              scale: 0.985,
              onTap: onTapBalance,
              child: saldoHeader,
            )
          else
            saldoHeader,
          if (onWithdraw != null || showDetailsHint) ...[
            const SizedBox(height: 14),
            Divider(
              height: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: .16),
            ),
            const SizedBox(height: 4),
            ElevatedButton(
              onPressed: onWithdraw,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.transparent,
                disabledForegroundColor: Colors.white.withValues(alpha: 0.48),
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                minimumSize: const Size.fromHeight(40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Row(
                children: [
                  Text(
                    'Solicitar saque',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Spacer(),
                  Icon(LucideIcons.arrowUpRight, size: 18),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ecoPointsRow({bool mostrarSeta = false}) => Row(
    children: [
      const EcoPointsIcon(size: 19, color: AppColors.gold),
      const SizedBox(width: 9),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_formatarPontos(wallet.ecopointsTotal)} EcoPoints',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Missões, nível e recompensas',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .76),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      if (mostrarSeta)
        Icon(
          LucideIcons.chevronRight,
          size: 16,
          color: Colors.white.withValues(alpha: .88),
        ),
    ],
  );

  static String _formatarPontos(int value) {
    final digits = value.abs().toString();
    final groups = <String>[];
    for (var end = digits.length; end > 0; end -= 3) {
      groups.insert(0, digits.substring(math.max(0, end - 3), end));
    }
    return '${value < 0 ? '-' : ''}${groups.join('.')}';
  }
}
