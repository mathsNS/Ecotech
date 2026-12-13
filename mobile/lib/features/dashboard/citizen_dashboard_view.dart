import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/dashboard/dashboard_data.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/ecopoints_icon.dart';
import '../../shared/widgets/reward_celebration_dialog.dart';

class CitizenDashboardView extends ConsumerStatefulWidget {
  const CitizenDashboardView({
    required this.data,
    required this.onRefresh,
    super.key,
  });

  final DashboardData data;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<CitizenDashboardView> createState() =>
      _CitizenDashboardViewState();
}

class _CitizenDashboardViewState extends ConsumerState<CitizenDashboardView> {
  bool _showAll = false;
  bool _checouCelebracao = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _verificarRecompensa());
  }

  Future<void> _verificarRecompensa() async {
    if (!mounted || _checouCelebracao) return;
    _checouCelebracao = true;
    final candidatas = widget.data.entregas
        .where(entregaElegivelParaCelebracao)
        .toList();
    if (candidatas.isEmpty) return;
    final storage = ref.read(rewardCelebrationStorageProvider);
    final celebradas = await storage.listarCelebradas();
    final nova = candidatas
        .where((e) => !celebradas.contains(e.id))
        .firstOrNull;
    if (nova == null || !mounted) return;
    await storage.marcarCelebrada(nova.id);
    if (!mounted) return;
    await showRewardCelebrationDialog(context, entrega: nova);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final metrics = data.metricas;
    final firstName = data.usuario.nome.trim().split(RegExp(r'\s+')).first;
    final devices = (metrics['dispositivos'] as num?)?.toInt() ?? 0;
    final visibleIncentives = data.entregas.take(_showAll ? 6 : 3).toList();

    return ColoredBox(
      color: AppColors.canvas,
      child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: widget.onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bem-vindo de volta,',
                        style: TextStyle(
                          color: AppColors.textLight,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      OverflowBar(
                        alignment: MainAxisAlignment.spaceBetween,
                        spacing: 10,
                        overflowSpacing: 10,
                        children: [
                          Text(
                            'Olá, $firstName!',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 29,
                              height: 1.08,
                              letterSpacing: -0.6,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),

                          _TierSummary(
                            tier: '${metrics['tier'] ?? 'Bronze'}',
                            devices: devices,
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _BalanceCard(metrics: metrics),
                      const SizedBox(height: 24),
                      const _QuickActionsRow(),
                      const SizedBox(height: 24),
                      _MissionCard(data: data),
                      const SizedBox(height: 28),
                      _IncentivesHeader(
                        completed: data.totalEntregasConcluidas,
                      ),
                      const SizedBox(height: 12),
                      if (visibleIncentives.isEmpty)
                        const _EmptyIncentives()
                      else
                        Column(
                          children: [
                            for (
                              var i = 0;
                              i < visibleIncentives.length;
                              i++
                            ) ...[
                              _IncentiveRow(visibleIncentives[i]),
                              if (i < visibleIncentives.length - 1)
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: AppColors.divider,
                                ),
                            ],
                          ],
                        ),
                      if (data.entregas.length > 3) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                setState(() => _showAll = !_showAll),
                            icon: Icon(
                              _showAll
                                  ? LucideIcons.chevronUp
                                  : LucideIcons.chevronDown,
                              size: 18,
                            ),
                            label: Text(
                              _showAll
                                  ? 'Mostrar menos'
                                  : 'Ver todos (${data.entregas.length})',
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryDark,
                              backgroundColor: AppColors.background,
                              elevation: 2,
                              shadowColor: AppColors.cardShadow,
                              side: BorderSide.none,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TierSummary extends StatelessWidget {
  const _TierSummary({required this.tier, required this.devices});

  final String tier;
  final int devices;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: () => context.push('/gamificacao'),
    scale: 0.96,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        TierBadgePill(tier: tier),
        const SizedBox(height: 5),
        Text(
          '$devices aparelhos reciclados',
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.metrics});

  final Map<String, dynamic> metrics;

  @override
  Widget build(BuildContext context) {
    final saldoPendente = (metrics['saldo_pendente'] as num?)?.toDouble() ?? 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.gradientStart,
            AppColors.gradientMid,
            AppColors.gradientEnd,
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppShadows.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: 12,
            overflowSpacing: 16,
            children: [
              _BalanceValue(
                icon: LucideIcons.wallet,
                iconColor: const Color(0xFFD6EFE1),
                label: 'Saldo disponível',
                value: AppFormatters.moeda(metrics['saldo']),
                large: true,
              ),
              AppTapScale(
                onTap: () => context.push('/gamificacao'),
                scale: 0.96,
                child: _BalanceValue(
                  icon: LucideIcons.award,
                  iconWidget: const EcoPointsIcon(
                    size: 16,
                    color: AppColors.gold,
                  ),
                  iconColor: AppColors.gold,
                  label: 'EcoPoints',
                  value: _points(metrics['pontos']),
                ),
              ),
            ],
          ),
          if (saldoPendente > 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Pendente: ${AppFormatters.moeda(saldoPendente)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .92),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: .16),
          ),
          const SizedBox(height: 12),
          AppTapScale(
            onTap: () => context.go('/carteira'),
            scale: 0.98,
            child: const Row(
              children: [
                Text(
                  'Sacar via Pix',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Spacer(),
                Icon(LucideIcons.arrowUpRight, size: 18, color: Colors.white),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _points(dynamic value) {
    final number = (value as num?)?.toInt() ?? 0;
    final digits = number.toString();
    final groups = <String>[];
    for (var end = digits.length; end > 0; end -= 3) {
      groups.insert(0, digits.substring(math.max(0, end - 3), end));
    }
    return groups.join('.');
  }
}

class _BalanceValue extends StatelessWidget {
  const _BalanceValue({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.iconWidget,
    this.large = false,
  });

  final IconData icon;
  final Widget? iconWidget;
  final Color iconColor;
  final String label;
  final String value;
  final bool large;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: large
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.end,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget ?? Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .84),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontSize: large ? 32 : 24,
            fontWeight: FontWeight.w800,
            letterSpacing: large ? -0.6 : -0.3,
            height: 1.05,
          ),
        ),
      ),
    ],
  );
}

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final escala = MediaQuery.textScalerOf(context).scale(12) / 12;
      final colunas = constraints.maxWidth >= 300 * escala ? 4 : 2;
      final largura = (constraints.maxWidth - 8 * (colunas - 1)) / colunas;
      const atalhos = [
        _QuickActionTile(
          icon: LucideIcons.truck,
          label: 'Coleta\nem casa',
          route: '/solicitacoes/nova?tipo=domiciliar',
        ),
        _QuickActionTile(
          icon: LucideIcons.mapPin,
          label: 'Pontos\npróximos',
          route: '/pontos',
        ),
        _QuickActionTile(
          icon: LucideIcons.wallet,
          label: 'Carteira\nPix',
          route: '/carteira',
          useGo: true,
        ),
        _QuickActionTile(
          icon: LucideIcons.trophy,
          label: 'Missões',
          route: '/gamificacao',
          highlighted: true,
        ),
      ];
      return Wrap(
        spacing: 8,
        runSpacing: 18,
        children: [
          for (final atalho in atalhos) SizedBox(width: largura, child: atalho),
        ],
      );
    },
  );
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.route,
    this.highlighted = false,
    this.useGo = false,
  });

  final IconData icon;
  final String label;
  final String route;
  final bool highlighted;
  final bool useGo;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: () => useGo ? context.go(route) : context.push(route),
    scale: 0.94,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: highlighted ? AppColors.goldSoft : AppColors.secondary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            icon,
            size: 22,
            color: highlighted ? AppColors.goldText : AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: const TextStyle(
            fontSize: 12,
            height: 1.22,
            fontWeight: FontWeight.w600,
            color: AppColors.textDark,
          ),
        ),
      ],
    ),
  );
}

class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final mission = data.missao ?? const {};
    final current = (mission['atual'] as num?)?.toInt() ?? 0;
    final goal = (mission['meta'] as num?)?.toInt() ?? 1;
    final remaining = math.max(0, goal - current);
    final progress = goal <= 0 ? 0.0 : (current / goal).clamp(0, 1).toDouble();

    return AppTapScale(
      onTap: () => context.push('/gamificacao'),
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(22),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MISSÃO ATUAL',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${mission['titulo'] ?? 'Recicle seus aparelhos'}',
                        style: const TextStyle(
                          fontSize: 19,
                          letterSpacing: -0.3,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    '$current / $goal',
                    style: const TextStyle(
                      color: AppColors.primaryDark,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 11,
                backgroundColor: AppColors.secondary,
                valueColor: const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              remaining == 0
                  ? 'Missão concluída'
                  : 'Faltam só $remaining aparelhos para completar',
              style: const TextStyle(
                color: AppColors.textLight,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: AppColors.goldSoft,
                borderRadius: BorderRadius.circular(18),
                boxShadow: AppShadows.subtle,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.gift,
                      color: AppColors.goldText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PRÓXIMA RECOMPENSA',
                          style: TextStyle(
                            color: AppColors.goldText,
                            fontSize: 10,
                            letterSpacing: 0.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '+${mission['recompensa_pontos'] ?? 0} EcoPoints ao completar',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: AppColors.goldText,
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

class _IncentivesHeader extends StatelessWidget {
  const _IncentivesHeader({required this.completed});

  final int completed;

  @override
  Widget build(BuildContext context) => OverflowBar(
    spacing: 8,
    overflowSpacing: 6,
    alignment: MainAxisAlignment.spaceBetween,
    children: [
      const Text(
        'Últimos incentivos',
        style: TextStyle(
          fontSize: 19,
          letterSpacing: -0.3,
          fontWeight: FontWeight.w800,
          color: AppColors.textDark,
        ),
      ),
      AppTapScale(
        onTap: () => context.push('/entregas'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$completed concluídos',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    ],
  );
}

class _IncentiveRow extends StatelessWidget {
  const _IncentiveRow(this.delivery);

  final EntregaResumo delivery;

  @override
  Widget build(BuildContext context) {
    final norm = delivery.status.toLowerCase();
    final paid = norm == 'finalizado' || norm == 'pago';
    final canceled = norm == 'cancelado';
    final statusLabel = paid
        ? 'Pago'
        : canceled
        ? 'Cancelado'
        : 'Pendente';
    final statusColor = paid
        ? AppColors.textLight
        : canceled
        ? AppColors.errorText
        : AppColors.goldText;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(
            paid ? LucideIcons.packageCheck : LucideIcons.clock,
            size: 20,
            color: AppColors.textLight,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  delivery.empresa,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '• $statusLabel · ${AppFormatters.dataTexto(delivery.data)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '+ ${AppFormatters.moeda(delivery.valor)}',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: paid ? AppColors.primary : AppColors.textLight,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyIncentives extends StatelessWidget {
  const _EmptyIncentives();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.card,
    ),
    child: const Column(
      children: [
        Icon(LucideIcons.packageOpen, size: 28, color: AppColors.textMuted),
        SizedBox(height: 10),
        Text(
          'Nenhum incentivo registrado ainda',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Toque no botão + abaixo para agendar seu primeiro descarte.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.textLight),
        ),
      ],
    ),
  );
}
