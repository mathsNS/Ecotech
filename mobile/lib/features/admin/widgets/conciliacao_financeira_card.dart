import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/admin/admin_data.dart';
import '../../../shared/widgets/app_states.dart';

class ConciliacaoFinanceiraCard extends StatelessWidget {
  const ConciliacaoFinanceiraCard(this.dados, {super.key});
  final ConciliacaoFinanceira dados;

  @override
  Widget build(BuildContext context) {
    final total = dados.total;
    return AppSectionCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: const Icon(LucideIcons.landmark, color: AppColors.primary),
        title: const Text(
          'Conciliação financeira',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        subtitle: Text(
          switch (total) {
            0 => 'Nenhuma divergência encontrada',
            1 => '1 registro para conferir',
            _ => '$total registros para conferir',
          },
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: total == 0 ? AppColors.primary : AppColors.warningText,
          ),
        ),
        children: [
          const Text(
            'Conferência de reservas, repasses e créditos antigos. Nenhum saldo é alterado aqui.',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.textLight,
            ),
          ),
          if (total > dados.itens.length)
            Text('Mostrando ${dados.itens.length} de $total registros.'),
          for (final item in dados.itens) _Divergencia(item),
        ],
      ),
    );
  }
}

class _Divergencia extends StatelessWidget {
  const _Divergencia(this.item);
  final DivergenciaFinanceira item;

  @override
  Widget build(BuildContext context) {
    final origem = switch (item.grupo) {
      'reserva' => 'Saque',
      'repasse' => 'Coleta',
      _ => 'Entrega',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 26, color: AppColors.border),
        Text(
          item.motivo,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        SelectableText(
          '$origem #${item.referencia}',
          style: const TextStyle(fontSize: 12, color: AppColors.textLight),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 20,
          runSpacing: 6,
          children: [
            _valor('Na origem', item.esperado),
            _valor('No extrato', item.registrado),
          ],
        ),
      ],
    );
  }

  Widget _valor(String titulo, double valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        titulo,
        style: const TextStyle(fontSize: 12, color: AppColors.textLight),
      ),
      Text(
        AppFormatters.moeda(valor),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    ],
  );
}
