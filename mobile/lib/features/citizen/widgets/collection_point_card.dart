import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/citizen/citizen_data.dart';

class CollectionPointCard extends StatelessWidget {
  const CollectionPointCard({
    required this.point,
    required this.onSelect,
    this.onOpenDetails,
    this.selected = false,
    super.key,
  });

  final PontoColetaData point;
  final VoidCallback onSelect;
  final VoidCallback? onOpenDetails;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final closed = point.fechadoAgora;
    final livrePct = point.capacidadeKg > 0
        ? point.disponibilidadePercentual.clamp(0, 100).toDouble()
        : 0.0;
    final ratioLivre = point.capacidadeKg > 0
        ? (1 - point.ocupacaoKg / point.capacidadeKg).clamp(0, 1).toDouble()
        : 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: selected
          ? AppColors.secondary
          : (closed ? const Color(0xFFF9FAF9) : AppColors.background),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenDetails,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Opacity(
            opacity: closed ? 0.78 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cabeçalho limpo: status inline, destaque sutil e distância
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: closed
                                ? const Color(0xFF9CA3AF)
                                : (point.aceitaEntrega
                                      ? AppColors.success
                                      : AppColors.warning),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            closed
                                ? 'Fechado no momento'
                                : (point.aceitaEntrega
                                      ? 'Aberto agora'
                                      : 'Lotado'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: closed
                                  ? AppColors.textLight
                                  : (point.aceitaEntrega
                                        ? AppColors.primary
                                        : AppColors.warningText),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (point.destaqueAtivo && point.destaqueSelo != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.badgeCheck,
                            size: 13,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              point.destaqueSelo!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (point.distanciaKm != null)
                      Text(
                        formatarDistanciaKm(point.distanciaKm!),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),

                // Nome, empresa e avaliação
                Text(
                  point.nome,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: closed ? AppColors.textLight : AppColors.textDark,
                    letterSpacing: -0.1,
                  ),
                ),
                if (point.empresa.isNotEmpty || point.totalAvaliacoes > 0) ...[
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (point.empresa.isNotEmpty)
                        Text(
                          point.empresa,
                          style: const TextStyle(
                            color: AppColors.textLight,
                            fontSize: 13,
                          ),
                        ),
                      if (point.totalAvaliacoes > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.star,
                              size: 13,
                              color: AppColors.textLight,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${AppFormatters.numero(point.notaMedia, casas: 1)} (${point.totalAvaliacoes})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),

                // Endereço
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.mapPin,
                        size: 14,
                        color: AppColors.textLight,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        point.endereco,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textDark,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),

                // Horário
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.clock3,
                        size: 14,
                        color: AppColors.textLight,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        closed && point.proximoHorario != null
                            ? 'Fechado · ${point.proximoHorario}'
                            : (point.statusTexto.isNotEmpty
                                  ? point.statusTexto
                                  : point.horarioResumo),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textLight,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Capacidade limpa
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${AppFormatters.numero(point.ocupacaoKg)} / ${AppFormatters.numero(point.capacidadeKg)} kg',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textLight,
                      ),
                    ),
                    Text(
                      '${AppFormatters.numero(livrePct)}% livre',
                      style: TextStyle(
                        fontSize: 12,
                        color: point.aceitaEntrega && !closed
                            ? AppColors.primary
                            : AppColors.textLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: ratioLivre,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(6),
                  backgroundColor: AppColors.divider,
                  valueColor: AlwaysStoppedAnimation(
                    closed ? const Color(0xFF9CA3AF) : AppColors.primary,
                  ),
                  semanticsLabel: 'Capacidade livre',
                ),
                const SizedBox(height: 14),

                // Botão único limpo (tocar no card expande os detalhes)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: point.aceitaEntrega
                        ? (closed && onOpenDetails != null
                              ? onOpenDetails
                              : onSelect)
                        : null,
                    style: closed
                        ? ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFECEFED),
                            foregroundColor: AppColors.textDark,
                            elevation: 0,
                          )
                        : ElevatedButton.styleFrom(elevation: 0),
                    child: Text(
                      closed
                          ? 'Ver horários'
                          : (selected
                                ? 'Manter este ponto'
                                : 'Selecionar ponto'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
