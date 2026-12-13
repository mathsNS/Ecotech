import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/dashboard/dashboard_data.dart';
import '../../shared/widgets/dashboard_widgets.dart';

const _pageBackground = AppColors.canvas;
const _deepGreen = AppColors.primaryDark;
const _softGreen = AppColors.navSelectedPill;

class CompanyDashboardView extends StatelessWidget {
  const CompanyDashboardView({
    required this.data,
    required this.onRefresh,
    super.key,
  });

  final DashboardData data;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final firstName = data.usuario.nome.trim().split(RegExp(r'\s+')).first;
    final weight =
        (data.metricas['peso_processado_kg'] as num?)?.toDouble() ?? 0;
    return ColoredBox(
      color: _pageBackground,
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 26, 16, 38),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Olá, $firstName!',
                        style: const TextStyle(
                          fontSize: 30,
                          height: 1.08,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111315),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sua empresa já processou ${AppFormatters.numero(weight)} kg de lixo eletrônico',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF5D6268),
                        ),
                      ),
                      const SizedBox(height: 21),
                      _MonthlySummary(data),
                      const SizedBox(height: 18),
                      _PnrsHighlightCard(data),
                      const SizedBox(height: 26),
                      const Text('Ações rápidas', style: _SectionStyles.title),
                      const SizedBox(height: 14),
                      const DashboardColumns(
                        minWidth: 386,
                        children: [
                          _QuickAction(
                            icon: Icons.location_on_outlined,
                            title: 'Pontos de Coleta',
                            subtitle: 'Gerencie entregas',
                            button: 'Gerenciar',
                            route: '/empresa/pontos',
                          ),
                          _QuickAction(
                            icon: Icons.workspace_premium_outlined,
                            title: 'Seu plano',
                            subtitle: 'Veja e atualize',
                            button: 'Ver planos',
                            route: '/planos',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const _WideQuickAction(
                        icon: Icons.warehouse_outlined,
                        title: 'Bases Operacionais',
                        subtitle: 'Configure raio de coleta, capacidade e atendimento domiciliar',
                        route: '/empresa/bases',
                      ),
                      const SizedBox(height: 33),
                      const Text(
                        'Desempenho e impacto',
                        style: _SectionStyles.title,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Visão dos últimos seis meses e distribuição dos materiais processados.',
                        style: _SectionStyles.subtitle,
                      ),
                      const SizedBox(height: 17),
                      _PerformanceCard(data),
                      const SizedBox(height: 32),
                      _ProcessingSection(data),
                    ],
                  ),
                ),
              ),
            ),
            const _CompanyFooter(),
          ],
        ),
      ),
    );
  }
}

abstract final class _SectionStyles {
  static const title = TextStyle(
    fontSize: 21,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: Color(0xFF151719),
  );
  static const subtitle = TextStyle(
    fontSize: 13.5,
    height: 1.55,
    color: Color(0xFF5D6268),
  );
}

class _PnrsHighlightCard extends StatelessWidget {
  const _PnrsHighlightCard(this.data);
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final weight =
        (data.metricas['peso_processado_kg'] as num?)?.toDouble() ?? 0;
    final finished = (data.metricas['finalizadas'] as num?)?.toInt() ?? 0;
    final co2Evitado = weight * 1.44;
    return Container(
      key: const Key('dashboard_empresa_pnrs_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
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
                  color: _softGreen,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  LucideIcons.fileText,
                  color: _deepGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONFORMIDADE PNRS & ESG',
                      style: AppTextStyles.sectionEyebrow,
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Relatórios e rastreabilidade',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DashboardColumns(
            minWidth: 314,
            children: [
              _PnrsStatTile(
                label: 'Destinação',
                value: '${AppFormatters.numero(weight)} kg',
              ),
              _PnrsStatTile(label: 'MTRs / Concluídas', value: '$finished'),
              _PnrsStatTile(
                label: 'CO₂ evitado',
                value: '${AppFormatters.numero(co2Evitado)} kg',
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('dashboard_empresa_btn_relatorios'),
              onPressed: () => context.push('/relatorios'),
              icon: const Icon(LucideIcons.chartColumn, size: 18),
              label: const Text('Abrir relatórios PNRS'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PnrsStatTile extends StatelessWidget {
  const _PnrsStatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: _deepGreen,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textLight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _MonthlySummary extends StatelessWidget {
  const _MonthlySummary(this.data);

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final metrics = data.metricas;
    final weight = (metrics['peso_processado_kg'] as num?)?.toDouble() ?? 0;
    final finished = (metrics['finalizadas'] as num?)?.toInt() ?? 0;
    final active = (metrics['ativas'] as num?)?.toInt() ?? 0;
    final activeMonth = data.meses.reversed
        .where((month) => month.pesoKg > 0)
        .map((month) => _monthName(month.mes))
        .firstOrNull;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 19, 20, 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A6C4D), Color(0xFF174E31)],
        ),
        borderRadius: BorderRadius.circular(19),
        boxShadow: const [
          BoxShadow(
            color: Color(0x240F3322),
            blurRadius: 12,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Resumo do mês',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      activeMonth == null
                          ? 'Aguardando a primeira movimentação'
                          : '$activeMonth está movimentado',
                      style: const TextStyle(
                        color: Color(0xFFD2E3DA),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.eco_outlined,
                  color: Colors.white,
                  size: 23,
                ),
              ),
            ],
          ),
          const SizedBox(height: 25),
          DashboardColumns(
            minWidth: 275,
            children: [
              _SummaryValue(
                label: 'Peso processado',
                value: '${AppFormatters.numero(weight, casas: 1)} kg',
                icon: LucideIcons.scale,
              ),
              _SummaryValue(
                label: 'Receita recebida',
                value: AppFormatters.moeda(metrics['saldo']),
                icon: LucideIcons.banknote,
                warm: true,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _SummaryPill(
                icon: Icons.emoji_events_outlined,
                text: '$finished Finalizadas',
              ),
              _SummaryPill(
                icon: Icons.nature_people_outlined,
                text: '$active Operações ativas',
                strong: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _monthName(String value) {
    const names = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    final month = int.tryParse(value.split('/').first);
    return month != null && month >= 1 && month <= 12
        ? names[month - 1]
        : value;
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    required this.label,
    required this.value,
    required this.icon,
    this.warm = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool warm;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xFFC5D9CE), fontSize: 11.5),
      ),
      const SizedBox(height: 5),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          maxLines: 1,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 11),
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: warm
              ? AppColors.gold.withValues(alpha: .26)
              : Colors.white.withValues(alpha: .18),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 18,
          color: warm ? const Color(0xFFFCE08B) : Colors.white,
        ),
      ),
    ],
  );
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.icon,
    required this.text,
    this.strong = false,
  });

  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: strong ? .20 : .14),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: Colors.white.withValues(alpha: strong ? .98 : .90),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: strong ? .98 : .90),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _PerformanceCard extends StatelessWidget {
  const _PerformanceCard(this.data);

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final categoryMax = data.categorias.fold<double>(
      0,
      (value, category) => math.max(value, category.pesoKg),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 18, 15, 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Peso processado por mês',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _softGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '6 meses',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            data.comparativoMensal == null
                ? 'Comparativo disponível após dois meses com movimentação'
                : '${data.comparativoMensal! >= 0 ? '+' : ''}${AppFormatters.numero(data.comparativoMensal)}% comparado ao mês anterior',
            style: const TextStyle(fontSize: 11, color: Color(0xFF5D6268)),
          ),
          const SizedBox(height: 17),
          _MonthlyChart(data.meses),
          const SizedBox(height: 20),
          _ImpactMetrics(data.metricas),
          if (data.categorias.isNotEmpty) ...[
            const SizedBox(height: 19),
            ...data.categorias
                .take(3)
                .map((category) => _CategoryProgress(category, categoryMax)),
          ],
        ],
      ),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart(this.months);

  final List<MesDashboard> months;

  @override
  Widget build(BuildContext context) {
    final maxWeight = months.fold<double>(
      0,
      (value, item) => math.max(value, item.pesoKg),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
        final width = math.max(
          constraints.maxWidth,
          months.length * 49.0 * scale,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: months.map((month) {
                final active = month.pesoKg > 0;
                final height = active && maxWeight > 0
                    ? math.max(38.0, 120 * month.pesoKg / maxWeight)
                    : 39.0;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          active
                              ? '${month.pesoKg.toStringAsFixed(0)} kg'
                              : '-',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Container(
                          height: height,
                          decoration: BoxDecoration(
                            color: active
                                ? const Color(0xFF398A62)
                                : const Color(0xFFF0F3F5),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(11),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          month.mes,
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: Color(0xFF60666C),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}

class _ImpactMetrics extends StatelessWidget {
  const _ImpactMetrics(this.metrics);

  final Map<String, dynamic> metrics;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('${AppFormatters.numero(metrics['co2_evitado_kg'])} kg', 'CO₂ evitado'),
      (
        '${AppFormatters.numero(metrics['taxa_reciclagem_percentual'])}%',
        'Taxa de reciclagem',
      ),
      (
        '${AppFormatters.numero(metrics['peso_processado_kg'])} kg',
        'Peso processado',
      ),
    ];
    return DashboardColumns(
      minWidth: 316,
      spacing: 8,
      children: [
        for (final (value, label) in items)
          _PnrsStatTile(value: value, label: label),
      ],
    );
  }
}

class _CategoryProgress extends StatelessWidget {
  const _CategoryProgress(this.category, this.maxWeight);

  final CategoriaDashboard category;
  final double maxWeight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category.nome,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${AppFormatters.numero(category.pesoKg)} kg',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF62686E),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: maxWeight <= 0
                  ? 0
                  : (category.pesoKg / maxWeight).clamp(0, 1).toDouble(),
              minHeight: 7,
              backgroundColor: const Color(0xFFE8EDEF),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF34865E)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProcessingSection extends StatelessWidget {
  const _ProcessingSection(this.data);

  final DashboardData data;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: Text(
              'Solicitações em\nprocessamento',
              style: _SectionStyles.title,
            ),
          ),
          TextButton(
            onPressed: () => context.push('/empresa/operacoes'),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Ver todas'),
                SizedBox(width: 5),
                Icon(Icons.arrow_outward_rounded, size: 16),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 15),
      if (data.emProcessamento.isEmpty)
        const _EmptyProcessing()
      else
        ...data.emProcessamento
            .take(2)
            .map(
              (request) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ProcessingCard(request),
              ),
            ),
    ],
  );
}

class _ProcessingCard extends StatelessWidget {
  const _ProcessingCard(this.request);

  final SolicitacaoResumo request;

  @override
  Widget build(BuildContext context) {
    final shortId = request.id.substring(0, math.min(8, request.id.length));
    final location =
        request.baseOperacional ?? request.pontoColeta ?? request.cidadao;
    return InkWell(
      borderRadius: BorderRadius.circular(19),
      onTap: () => context.push('/empresa/operacoes/${request.id}'),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          boxShadow: AppShadows.card,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: _softGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: AppColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Solicitação #$shortId',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${AppFormatters.numero(request.pesoKg, casas: 2)} kg - $location',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF62686E),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE7A7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'EM PROCESSAMENTO',
                          style: TextStyle(
                            color: Color(0xFF8B5A00),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),

                      Text(
                        AppFormatters.data(request.dataCriacao),
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF62686E),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProcessing extends StatelessWidget {
  const _EmptyProcessing();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      boxShadow: AppShadows.card,
    ),
    child: const Text(
      'Nenhuma solicitação em processamento.',
      textAlign: TextAlign.center,
      style: TextStyle(color: Color(0xFF62686E)),
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.button,
    required this.route,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String button;
  final String route;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 124),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      boxShadow: AppShadows.card,
    ),
    child: Column(
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFE1F4E8),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: _deepGreen, size: 20),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF62686E),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => context.push(route),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(40),
              padding: const EdgeInsets.symmetric(vertical: 8),
              backgroundColor: _deepGreen,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            child: Text(
              button,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    ),
  );
}

class _WideQuickAction extends StatelessWidget {
  const _WideQuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.route,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.background,
    borderRadius: BorderRadius.circular(19),
    child: InkWell(
      borderRadius: BorderRadius.circular(19),
      onTap: () => context.push(route),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(19),
          boxShadow: AppShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: AppColors.secondary,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: _deepGreen, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    ),
  );
}

class _CompanyFooter extends StatelessWidget {
  const _CompanyFooter();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: AppColors.darkFooter,
    padding: const EdgeInsets.fromLTRB(16, 34, 16, 116),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(
              'assets/images/ecotech navbar.png',
              width: 120,
              color: Colors.white,
              colorBlendMode: BlendMode.srcIn,
              semanticLabel: 'EcoTech',
            ),
            const SizedBox(height: 18),
            const Text(
              'Conectamos sua empresa a descartes responsáveis, com rastreabilidade operacional e relatórios ambientais.',
              style: TextStyle(
                color: AppColors.footerText,
                fontSize: 13.5,
                height: 1.65,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Links Rápidos',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            _FooterLink(
              label: 'Operações',
              onTap: () => context.go('/empresa/operacoes'),
            ),
            _FooterLink(
              label: 'Pontos de Coleta',
              onTap: () => context.push('/empresa/pontos'),
            ),
            _FooterLink(
              label: 'Relatórios',
              onTap: () => context.go('/relatorios'),
            ),
            const SizedBox(height: 21),
            Text(
              '© ${DateTime.now().year} EcoTech. Todos os direitos reservados.',
              style: const TextStyle(
                color: AppColors.footerMuted,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _FooterLink extends StatelessWidget {
  const _FooterLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Text(
        label,
        style: const TextStyle(color: Color(0xFFD7D9DA), fontSize: 13.5),
      ),
    ),
  );
}
