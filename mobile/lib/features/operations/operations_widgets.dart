import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_motion.dart';

const operationsBackground = AppColors.backgroundAlt;
const operationsBorder = AppColors.border;
const operationsMuted = AppColors.textLight;
const operationsDark = AppColors.textDark;
const operationsSoftGreen = AppColors.secondary;
const operationsDeepGreen = AppColors.primaryDark;

class OperationsMetric extends StatelessWidget {
  const OperationsMetric({
    required this.icon,
    required this.value,
    required this.label,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final int value;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      constraints: const BoxConstraints(minHeight: 133),
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 15),
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: selected ? AppShadows.hero : AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : operationsSoftGreen,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: selected ? Colors.white : operationsDeepGreen,
                ),
              ),
              const Spacer(),
              if (onTap != null && selected)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Filtro',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 24,
              height: 1,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : operationsDark,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? Colors.white.withValues(alpha: 0.88)
                  : operationsMuted,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return AppTapScale(onTap: onTap, scale: 0.97, child: card);
  }
}

class OperationsFilters extends StatelessWidget {
  const OperationsFilters({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  static const filters = <(String, String)>[
    ('Todos os estados', ''),
    ('Buscando empresa', 'Buscando Empresa'),
    ('Solicitado', 'Solicitado'),
    ('Coletado', 'Coletado'),
    ('Em processamento', 'Em Processamento'),
    ('Finalizadas', 'finalizadas'),
    ('Reciclado', 'Reciclado'),
    ('Reutilizado', 'Reutilizado'),
    ('Descartado', 'Descartado'),
    ('Cancelado', 'Cancelado'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'FILTRAR POR ESTADO',
              style: AppTextStyles.sectionEyebrow,
            ),
          ),
          if (selected.isNotEmpty)
            GestureDetector(
              onTap: () => onSelected(''),
              child: const Text(
                'Limpar filtro',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 40 + (MediaQuery.textScalerOf(context).scale(12) - 12),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 2),
          itemCount: filters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final filter = filters[index];
            final active = selected == filter.$2;
            return ChoiceChip(
              label: Text(filter.$1),
              selected: active,
              onSelected: (_) => onSelected(filter.$2),
              showCheckmark: false,
              elevation: active ? 2 : 1,
              shadowColor: AppColors.cardShadow,
              side: BorderSide.none,
              backgroundColor: Colors.white,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                color: active ? Colors.white : operationsDark,
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class OperationsSectionTitle extends StatelessWidget {
  const OperationsSectionTitle({required this.total, super.key});

  final int total;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Text(
          'Solicitações',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: operationsDark,
          ),
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFE7F1EC),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          '$total encontradas',
          style: const TextStyle(
            color: operationsDeepGreen,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class OperationsStatus extends StatelessWidget {
  const OperationsStatus(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase().replaceAll('_', ' ');
    final processing = normalized.contains('processamento');
    final collected = normalized == 'coletado';
    final cancelled = normalized == 'cancelado';
    final color = cancelled
        ? AppColors.errorText
        : collected || processing
        ? AppColors.warningText
        : AppColors.successText;
    final background = cancelled
        ? AppColors.errorSoft
        : collected || processing
        ? AppColors.warningSoft
        : AppColors.successSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        status.replaceAll('_', ' ').toUpperCase(),
        maxLines: 1,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class OperationsCard extends StatelessWidget {
  const OperationsCard({
    required this.title,
    required this.subtitle,
    required this.status,
    required this.weight,
    required this.date,
    required this.shortId,
    required this.onDetails,
    this.onSchedule,
    this.onChat,
    super.key,
  });

  final String title;
  final String subtitle;
  final String status;
  final String weight;
  final String date;
  final String shortId;
  final VoidCallback onDetails;
  final VoidCallback? onSchedule;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 11),
    padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: operationsDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OperationsStatus(status),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: operationsMuted),
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            const Icon(
              Icons.balance_outlined,
              size: 14,
              color: Color(0xFF277550),
            ),
            const SizedBox(width: 5),
            Text(
              weight,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 14),
            const Icon(
              Icons.calendar_month_outlined,
              size: 14,
              color: operationsMuted,
            ),
            const SizedBox(width: 5),
            Text(
              date,
              style: const TextStyle(fontSize: 10.5, color: operationsMuted),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                '#$shortId',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.monoId,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 41,
                child: FilledButton.icon(
                  onPressed: onDetails,
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text(
                    'Ver Detalhes',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: operationsDeepGreen,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
              ),
            ),
            if (onSchedule != null) ...[
              const SizedBox(width: 8),
              _CardAction(
                icon: Icons.calendar_month_outlined,
                label: 'Abrir agenda',
                onTap: onSchedule!,
              ),
            ],
            if (onChat != null) ...[
              const SizedBox(width: 8),
              _CardAction(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Abrir conversa',
                onTap: onChat!,
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: operationsSoftGreen,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          width: 40,
          height: 41,
          child: Icon(icon, size: 19, color: operationsDeepGreen),
        ),
      ),
    ),
  );
}

class OperationsPagination extends StatelessWidget {
  const OperationsPagination({
    required this.page,
    required this.totalPages,
    this.onPrevious,
    this.onNext,
    super.key,
  });

  final int page;
  final int totalPages;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
        Text(
          '$page de $totalPages',
          style: const TextStyle(fontSize: 12, color: operationsMuted),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
      ],
    ),
  );
}
