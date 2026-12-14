import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/finance/finance_data.dart';
import '../../../shared/widgets/app_motion.dart';

class RepasseTimeline extends StatelessWidget {
  const RepasseTimeline({required this.item, this.onTap, super.key});

  final ExtratoItemData item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final eventos = item.linhaTempo;
    final pendente =
        eventos.isNotEmpty &&
        !eventos.any((e) => e.tipo == 'LIBERACAO_REPASSE');
    return AppTapScale(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.empresa,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (onTap != null)
                  const Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: AppColors.textLight,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              AppFormatters.moeda(item.valor),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryDark,
              ),
            ),
            if (eventos.isEmpty)
              Text(
                '${item.status} · ${AppFormatters.dataTexto(item.data)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              )
            else ...[
              const Divider(height: 24, color: AppColors.border),
              for (var i = 0; i < eventos.length; i++)
                _Etapa(
                  evento: eventos[i],
                  ultima: !pendente && i == eventos.length - 1,
                ),
              if (pendente) const _Etapa(ultima: true),
            ],
          ],
        ),
      ),
    );
  }
}

class _Etapa extends StatelessWidget {
  const _Etapa({this.evento, required this.ultima});
  final EventoRepasse? evento;
  final bool ultima;

  @override
  Widget build(BuildContext context) {
    final dado = evento;
    final cor = dado == null ? AppColors.warningText : AppColors.primary;
    final titulo = switch (dado?.tipo) {
      'CREDITO_PENDENTE' => 'Crédito calculado',
      'LIBERACAO_REPASSE' => 'Repasse liberado',
      'AJUSTE_OVERRIDE' => 'Ajuste de valor',
      null => 'Aguardando repasse',
      _ => 'Movimentação',
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              const SizedBox(height: 2),
              Icon(
                dado == null ? LucideIcons.clock : LucideIcons.circleCheck,
                size: 16,
                color: cor,
              ),
              if (!ultima)
                Expanded(
                  child: Container(width: 1.5, color: AppColors.avatarBg),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: ultima ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 13,
                      color: cor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (dado != null)
                    Text(
                      '${AppFormatters.dataHoraTexto(dado.data)} · ${AppFormatters.moeda(dado.valor)}',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.textLight,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
