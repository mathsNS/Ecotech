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
            const Icon(LucideIcons.wallet, color: Color(0xFFD6EFE1), size: 16),
            const SizedBox(width: 6),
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
            if (showDetailsHint) ...[
              const SizedBox(width: 10),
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
          ],
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppFormatters.moeda(wallet.saldo),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontSize: 32,
              height: 1.05,
              letterSpacing: -0.6,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        22,
        22,
        22,
        onWithdraw != null || showDetailsHint ? 8 : 20,
      ),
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
              semanticLabel: 'Ver extrato do saldo disponível',
              scale: 0.985,
              onTap: onTapBalance,
              child: saldoHeader,
            )
          else
            saldoHeader,
          const SizedBox(height: 18),
          if (onTapEcoPoints == null)
            _ecoPointsRow()
          else
            AppTapScale(
              key: const Key('carteira_ecopoints_tap'),
              semanticLabel: 'Ver missões, nível e recompensas',
              onTap: onTapEcoPoints,
              scale: 0.985,
              child: _ecoPointsRow(mostrarSeta: true),
            ),
          if (onWithdraw != null || showDetailsHint) ...[
            const SizedBox(height: 16),
            Divider(
              height: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: .16),
            ),
            ElevatedButton(
              onPressed: onWithdraw,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.transparent,
                disabledForegroundColor: Colors.white.withValues(alpha: 0.68),
                shadowColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                minimumSize: const Size.fromHeight(48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: Text(
                      'Solicitar saque',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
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
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Missões, nível e recompensas',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .90),
                fontSize: 12,
                height: 1.35,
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
