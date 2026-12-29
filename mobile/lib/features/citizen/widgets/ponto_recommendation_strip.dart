import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/citizen/citizen_data.dart';

/// Faixa de locais recomendados logo abaixo do mapa, priorizados pelo plano da empresa.
class PontoRecommendationStrip extends StatelessWidget {
  const PontoRecommendationStrip({
    required this.points,
    required this.onTapPoint,
    this.selectedPointId,
    super.key,
  });

  final List<PontoColetaData> points;
  final ValueChanged<PontoColetaData> onTapPoint;
  final String? selectedPointId;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recomendados para você',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Parceiros em destaque na sua região',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.goldSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.goldBorder),
              ),
              child: const Text(
                'Em destaque',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.goldText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 158,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: points.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final point = points[index];
              final isSelected = point.id == selectedPointId;
              final isTopTier = point.destaqueNivel >= 2;
              final closed = point.fechadoAgora;

              return SizedBox(
                width: 262,
                child: Material(
                  color: isSelected ? AppColors.secondary : AppColors.background,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    key: Key('rec_card_${point.id}'),
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onTapPoint(point),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : (isTopTier && !closed
                                    ? AppColors.goldBorder
                                    : AppColors.border),
                          width: isSelected ? 1.6 : 1,
                        ),
                        boxShadow: AppShadows.subtle,
                      ),
                      child: Opacity(
                        opacity: closed ? 0.72 : 1.0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isTopTier
                                          ? AppColors.goldSoft
                                          : AppColors.secondary,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isTopTier
                                              ? Icons.star_rounded
                                              : Icons.verified_outlined,
                                          size: 12,
                                          color: isTopTier
                                              ? AppColors.goldText
                                              : AppColors.primaryDark,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            point.destaqueSelo ?? 'Recomendado',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: isTopTier
                                                  ? AppColors.goldText
                                                  : AppColors.primaryDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (point.distanciaKm != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    formatarDistanciaKm(point.distanciaKm!),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              point.nome,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              point.empresa.isEmpty
                                  ? point.endereco
                                  : point.empresa,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textLight,
                              ),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: closed
                                        ? const Color(0xFF8E9791)
                                        : AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    closed ? 'Fechado agora' : 'Aberto agora',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: closed
                                          ? AppColors.textLight
                                          : AppColors.primary,
                                    ),
                                  ),
                                ),
                                if (point.totalAvaliacoes > 0) ...[
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 13,
                                    color: Color(0xFFD99B16),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    AppFormatters.numero(
                                      point.notaMedia,
                                      casas: 1,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                const Icon(
                                  LucideIcons.chevronRight,
                                  size: 16,
                                  color: AppColors.textLight,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
