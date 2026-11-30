import 'package:flutter/material.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/finance/finance_data.dart';

class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard(this.wallet, {super.key});
  final CarteiraData wallet;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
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
      boxShadow: const [
        BoxShadow(
          color: Color(0x28195437),
          blurRadius: 16,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white.withValues(alpha: .90),
              size: 19,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Saldo disponível',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .90),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          AppFormatters.moeda(wallet.saldo),
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: .22)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                color: AppColors.gold,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${wallet.pontos} EcoPontos acumulados',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${wallet.pontosPorReal} pontos = R\$ 1,00',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
