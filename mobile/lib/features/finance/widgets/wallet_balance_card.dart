import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/finance/finance_data.dart';
import '../../../shared/widgets/ecopoints_icon.dart';

class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard(
    this.wallet, {
    this.showDetailsHint = false,
    super.key,
  });

  final CarteiraData wallet;
  final bool showDetailsHint;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(24),
      boxShadow: AppShadows.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                LucideIcons.wallet,
                color: AppColors.primaryDark,
                size: 17,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Saldo disponível',
                style: TextStyle(
                  color: AppColors.textLight,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (showDetailsHint)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Extrato',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 15,
                    color: AppColors.primary,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          AppFormatters.moeda(wallet.saldo),
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: AppColors.primaryDark,
            fontSize: 34,
            height: 1.05,
            letterSpacing: -1.0,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 16),
        const Divider(height: 1, thickness: 1, color: Color(0xFFEDF1EE)),
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.goldSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: EcoPointsIcon(size: 20, color: AppColors.goldText),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_formatarPontos(wallet.ecopointsTotal)} EcoPoints',
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  const Text(
                    'Pontuação permanente de impacto e nível',
                    style: TextStyle(
                      color: AppColors.textLight,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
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
