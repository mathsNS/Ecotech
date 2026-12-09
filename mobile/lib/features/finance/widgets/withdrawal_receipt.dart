import 'package:flutter/material.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/finance/doacao_data.dart';
import '../../../data/finance/finance_data.dart';
import '../../../shared/widgets/app_states.dart';

class WithdrawalReceipt extends StatelessWidget {
  const WithdrawalReceipt(this.withdrawal, {this.donation, super.key});
  final SaqueData withdrawal;
  final DoacaoData? donation;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.secondary,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 28,
              color: AppColors.primaryDark,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Registro do saque',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        Text(
          AppFormatters.moeda(withdrawal.valor),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w900,
            color: AppColors.primaryDark,
          ),
        ),
        const Divider(height: 28),
        _LinhaRecibo('Método', withdrawal.metodo),
        if (withdrawal.titular != null && withdrawal.titular!.isNotEmpty)
          _LinhaRecibo('Titular', withdrawal.titular!),
        if (withdrawal.chavePix != null && withdrawal.chavePix!.isNotEmpty)
          _LinhaRecibo('Chave Pix', withdrawal.chavePix!),
        if (withdrawal.comprovanteProtocolo != null &&
            withdrawal.comprovanteProtocolo!.isNotEmpty)
          _LinhaRecibo(
            'Comprovante Pix',
            withdrawal.comprovanteProtocolo!,
          ),
        if (withdrawal.motivoRejeicao != null &&
            withdrawal.motivoRejeicao!.isNotEmpty)
          _LinhaRecibo('Motivo do estorno', withdrawal.motivoRejeicao!),
        if (donation != null) ...[
          _LinhaRecibo(
            'Doação solidária',
            '${AppFormatters.moeda(donation!.valor)} · ${donation!.causaTitulo}',
          ),
          _LinhaRecibo(
            'Protocolo doação',
            '${donation!.protocolo} (+${donation!.ecopointsBonus} EcoPoints)',
          ),
        ],
        _LinhaRecibo(
          'Status',
          withdrawal.status.isEmpty ? 'Pendente' : withdrawal.status,
          textoCompleto:
              'Status: ${withdrawal.status.isEmpty ? 'Pendente' : withdrawal.status}',
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppShadows.subtle,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                'Protocolo: ${withdrawal.id}',
                style: AppTextStyles.monoId.copyWith(
                  fontSize: 12,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Data: ${AppFormatters.dataHoraTexto(withdrawal.dataHora)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 28),
        const Text(
          'Registro demonstrativo. Não comprova transferência de dinheiro.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textLight),
        ),
      ],
    ),
  );
}

class _LinhaRecibo extends StatelessWidget {
  const _LinhaRecibo(this.rotulo, this.valor, {this.textoCompleto});

  final String rotulo;
  final String valor;
  final String? textoCompleto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      textoCompleto ?? '$rotulo: $valor',
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: AppColors.textDark,
      ),
    ),
  );
}
