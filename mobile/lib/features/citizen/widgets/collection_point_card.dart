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
    final isTopTier = point.destaqueAtivo && point.destaqueNivel >= 2;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: selected
          ? AppColors.secondary
          : (closed ? const Color(0xFFF8F9F8) : AppColors.background),
      elevation: selected ? 4 : (closed ? 0.5 : 2),
      shadowColor: AppColors.cardShadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: selected
              ? AppColors.primary
              : (isTopTier && !closed
                    ? AppColors.goldBorder
                    : AppColors.border),
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenDetails,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Opacity(
            opacity: closed ? 0.8 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Linha superior: status aberto/fechado, destaque do plano e distância
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _CardStatusChip(
                      closed: closed,
                      semCapacidade: !point.aceitaEntrega,
                    ),
                    if (point.destaqueAtivo && point.destaqueSelo != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isTopTier
                              ? AppColors.goldSoft
                              : AppColors.secondary,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isTopTier
                                ? AppColors.goldBorder
                                : AppColors.border,
                          ),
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
                                point.destaqueSelo!,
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
                    if (point.distanciaKm != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          formatarDistanciaKm(point.distanciaKm!),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Nome, empresa e avaliação
                Text(
                  point.nome,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: closed ? AppColors.textLight : AppColors.textDark,
                  ),
                ),
                if (point.empresa.isNotEmpty || point.totalAvaliacoes > 0) ...[
                  const SizedBox(height: 4),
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
                            fontSize: 13.5,
                          ),
                        ),
                      if (point.totalAvaliacoes > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: Color(0xFFD99B16),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${AppFormatters.numero(point.notaMedia, casas: 1)} (${point.totalAvaliacoes})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),

                // Endereço
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.location_on_outlined,
                        size: 17,
                        color: AppColors.textLight,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        point.endereco,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Horário / próximo horário
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.clock,
                        size: 15,
                        color: AppColors.textLight,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        closed && point.proximoHorario != null
                            ? 'Fechado no momento · ${point.proximoHorario}'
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
                const SizedBox(height: 14),

                // Capacidade
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      '${AppFormatters.numero(point.ocupacaoKg)} / ${AppFormatters.numero(point.capacidadeKg)} kg',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textLight,
                      ),
                    ),
                    Text(
                      '${AppFormatters.numero(livrePct)}% livre',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: point.aceitaEntrega && !closed
                            ? AppColors.primary
                            : AppColors.textLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: ratioLivre,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: AppColors.secondary,
                  valueColor: AlwaysStoppedAnimation(
                    closed ? const Color(0xFF9AA59E) : AppColors.primary,
                  ),
                  semanticsLabel: 'Capacidade livre',
                ),
                const SizedBox(height: 14),

                // Ação principal (e detalhes quando houver)
                if (onOpenDetails != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          closed
                              ? 'Toque para ver horários e detalhes'
                              : (point.aceitaEntrega
                                    ? 'Disponível para entrega'
                                    : 'Sem capacidade disponível'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: !closed && point.aceitaEntrega
                                ? AppColors.primary
                                : AppColors.textLight,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onOpenDetails,
                        child: const Text('Detalhes'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ] else ...[
                  Text(
                    closed
                        ? 'Fechado no momento'
                        : (point.aceitaEntrega
                              ? 'Disponível para entrega'
                              : 'Sem capacidade disponível'),
                    style: TextStyle(
                      color: !closed && point.aceitaEntrega
                          ? AppColors.primary
                          : AppColors.textLight,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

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
                            backgroundColor: const Color(0xFFE7ECE9),
                            foregroundColor: AppColors.textDark,
                            elevation: 0,
                          )
                        : null,
                    child: Text(
                      closed
                          ? 'Ver horários (fechado)'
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

class _CardStatusChip extends StatelessWidget {
  const _CardStatusChip({
    required this.closed,
    required this.semCapacidade,
  });

  final bool closed;
  final bool semCapacidade;

  @override
  Widget build(BuildContext context) {
    final bg = closed
        ? const Color(0xFFECEFED)
        : (semCapacidade ? AppColors.warningSoft : AppColors.successSoft);
    final fg = closed
        ? AppColors.textLight
        : (semCapacidade ? AppColors.warningText : AppColors.primaryDark);
    final dot = closed
        ? const Color(0xFF8E9791)
        : (semCapacidade ? AppColors.warning : AppColors.success);
    final text = closed
        ? 'Fechado no momento'
        : (semCapacidade ? 'Lotado' : 'Aberto agora');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
