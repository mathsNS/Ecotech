import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/citizen/citizen_data.dart';

/// Faixa editorial limpa de locais recomendados logo abaixo do mapa, priorizados pelo plano.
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
        const Text(
          'Recomendados para você',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Parceiros em destaque na sua região',
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.textLight,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: points.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final point = points[index];
              final isSelected = point.id == selectedPointId;
              final closed = point.fechadoAgora;

              return SizedBox(
                width: 264,
                child: Material(
                  color: isSelected ? AppColors.secondary : AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    key: Key('rec_card_${point.id}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onTapPoint(point),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      child: Opacity(
                        opacity: closed ? 0.72 : 1.0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Linha superior minimalista: etiqueta limpa + distância
                            Row(
                              children: [
                                Icon(
                                  LucideIcons.badgeCheck,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    point.destaqueSelo ?? 'Recomendado',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                if (point.distanciaKm != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    formatarDistanciaKm(point.distanciaKm!),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              point.nome,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                                letterSpacing: -0.1,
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
                                fontSize: 12.5,
                                color: AppColors.textLight,
                              ),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Container(
                                  width: 6.5,
                                  height: 6.5,
                                  decoration: BoxDecoration(
                                    color: closed
                                        ? const Color(0xFF9CA3AF)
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
                                      fontWeight: FontWeight.w500,
                                      color: closed
                                          ? AppColors.textLight
                                          : AppColors.textDark,
                                    ),
                                  ),
                                ),
                                if (point.totalAvaliacoes > 0) ...[
                                  const Icon(
                                    LucideIcons.star,
                                    size: 12,
                                    color: AppColors.textLight,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    AppFormatters.numero(
                                      point.notaMedia,
                                      casas: 1,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                const Icon(
                                  LucideIcons.arrowUpRight,
                                  size: 15,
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
