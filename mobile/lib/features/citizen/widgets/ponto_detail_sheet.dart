import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/citizen/citizen_data.dart';

Future<void> showPontoDetailSheet(
  BuildContext context, {
  required PontoColetaData point,
  required VoidCallback onSelect,
  bool selected = false,
  bool selectionMode = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: false,
  backgroundColor: Colors.transparent,
  builder: (sheetContext) => _PontoDetailSheetContent(
    point: point,
    selected: selected,
    selectionMode: selectionMode,
    onSelect: () {
      Navigator.of(sheetContext).pop();
      onSelect();
    },
  ),
);

class _PontoDetailSheetContent extends StatelessWidget {
  const _PontoDetailSheetContent({
    required this.point,
    required this.onSelect,
    required this.selected,
    required this.selectionMode,
  });

  final PontoColetaData point;
  final VoidCallback onSelect;
  final bool selected;
  final bool selectionMode;

  Future<void> _abrirRotas(BuildContext context) async {
    final query = point.temCoordenadas
        ? '${point.latitude},${point.longitude}'
        : Uri.encodeComponent(point.endereco);
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o aplicativo de mapas.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final closed = point.fechadoAgora;
    final livrePct = point.capacidadeKg > 0
        ? point.disponibilidadePercentual.clamp(0, 100).toDouble()
        : 0.0;
    final ratioLivre = point.capacidadeKg > 0
        ? (1 - point.ocupacaoKg / point.capacidadeKg).clamp(0, 1).toDouble()
        : 0.0;

    return DraggableScrollableSheet(
      initialChildSize: closed ? 0.66 : 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              // Barra única de arrasto
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  children: [
                    // Badges superiores: status, destaque do plano e distância
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusBadge(
                          closed: closed,
                          lotado: !closed && !point.aceitaEntrega,
                        ),
                        if (point.destaqueAtivo && point.destaqueSelo != null)
                          _PlanHighlightBadge(
                            label: point.destaqueSelo!,
                            topTier: point.destaqueNivel >= 2,
                          ),
                        if (point.distanciaKm != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.canvas,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.navigation,
                                  size: 12,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${formatarDistanciaKm(point.distanciaKm!)} de você',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Nome, empresa e avaliação
                    Text(
                      point.nome,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            point.empresa.isEmpty
                                ? 'Ponto parceiro EcoTech'
                                : point.empresa,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textLight,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (point.totalAvaliacoes > 0) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Color(0xFFD99B16),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${AppFormatters.numero(point.notaMedia, casas: 1)} (${point.totalAvaliacoes})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Aviso claro quando o local está fechado no momento
                    if (closed) ...[
                      Container(
                        key: const Key('ponto_fechado_banner'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F6F5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD7DDD9)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5EAE7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.schedule_rounded,
                                size: 18,
                                color: AppColors.textLight,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Este local está fechado no momento',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    point.proximoHorario != null &&
                                            point.proximoHorario!.isNotEmpty
                                        ? '${point.proximoHorario}. Não está disponível para entrega presencial agora, mas você pode agendar para o próximo horário aberto.'
                                        : 'Não está disponível para entrega presencial neste horário.',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: AppColors.textLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Endereço e botão de rotas
                    _DetailInfoCard(
                      icon: LucideIcons.mapPin,
                      title: 'Endereço',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            point.endereco,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => _abrirRotas(context),
                            icon: const Icon(LucideIcons.navigation, size: 15),
                            label: const Text('Como chegar'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Horário de funcionamento
                    _DetailInfoCard(
                      icon: LucideIcons.clock,
                      title: 'Horário de funcionamento',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (point.statusTexto.isNotEmpty) ...[
                            Text(
                              point.statusTexto,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: closed
                                    ? AppColors.textLight
                                    : AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            point.horarioResumo,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: AppColors.textLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Categorias aceitas
                    _DetailInfoCard(
                      icon: LucideIcons.cpu,
                      title: 'Materiais aceitos',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final cat in point.categoriasAceitas)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.secondary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                rotuloCategoriaAceita(cat),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Capacidade disponível
                    _DetailInfoCard(
                      icon: LucideIcons.packageCheck,
                      title: 'Capacidade de recebimento',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${AppFormatters.numero(point.ocupacaoKg)} / ${AppFormatters.numero(point.capacidadeKg)} kg',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textLight,
                                ),
                              ),
                              Text(
                                '${AppFormatters.numero(livrePct)}% livre',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: point.aceitaEntrega
                                      ? AppColors.primary
                                      : AppColors.textLight,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: ratioLivre,
                              minHeight: 8,
                              backgroundColor: AppColors.secondary,
                              valueColor: AlwaysStoppedAnimation(
                                closed
                                    ? const Color(0xFF9AA59E)
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Barra de ação fixa no rodapé do sheet
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  border: Border(top: BorderSide(color: AppColors.divider)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: closed && point.aceitaEntrega
                      ? OutlinedButton.icon(
                          onPressed: onSelect,
                          icon: const Icon(Icons.calendar_today_outlined, size: 18),
                          label: Text(
                            selectionMode
                                ? 'Agendar neste ponto para outro horário'
                                : 'Agendar entrega para quando abrir',
                          ),
                        )
                      : ElevatedButton(
                          onPressed: point.aceitaEntrega ? onSelect : null,
                          child: Text(
                            !point.aceitaEntrega
                                ? 'Sem capacidade disponível'
                                : (selected
                                      ? 'Manter este ponto'
                                      : (selectionMode
                                            ? 'Selecionar este ponto'
                                            : 'Entregar neste ponto')),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.closed, required this.lotado});
  final bool closed;
  final bool lotado;

  @override
  Widget build(BuildContext context) {
    final bg = closed
        ? const Color(0xFFECEFED)
        : (lotado ? AppColors.warningSoft : AppColors.successSoft);
    final fg = closed
        ? AppColors.textLight
        : (lotado ? AppColors.warningText : AppColors.primaryDark);
    final dot = closed
        ? const Color(0xFF8E9791)
        : (lotado ? AppColors.warning : AppColors.success);
    final label = closed
        ? 'Fechado no momento'
        : (lotado ? 'Capacidade cheia' : 'Aberto agora');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanHighlightBadge extends StatelessWidget {
  const _PlanHighlightBadge({required this.label, required this.topTier});
  final String label;
  final bool topTier;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: topTier ? AppColors.goldSoft : AppColors.secondary,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: topTier ? AppColors.goldBorder : AppColors.border,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          topTier ? Icons.star_rounded : Icons.verified_outlined,
          size: 13,
          color: topTier ? AppColors.goldText : AppColors.primaryDark,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: topTier ? AppColors.goldText : AppColors.primaryDark,
          ),
        ),
      ],
    ),
  );
}

class _DetailInfoCard extends StatelessWidget {
  const _DetailInfoCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: AppColors.primary),
            const SizedBox(width: 7),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}
