import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/gamification/gamificacao_data.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/ecopoints_icon.dart';

String formatarInteiroPtBr(int value) {
  final digits = value.abs().toString();
  final groups = <String>[];
  for (var end = digits.length; end > 0; end -= 3) {
    groups.insert(0, digits.substring(math.max(0, end - 3), end));
  }
  return '${value < 0 ? '-' : ''}${groups.join('.')}';
}

String formatarMultiplicador(double mult) =>
    '${mult.toStringAsFixed(mult == mult.roundToDouble() ? 1 : 2).replaceAll('.', ',')}x';

class GamificacaoHeroCard extends StatelessWidget {
  const GamificacaoHeroCard({
    required this.resumo,
    required this.tier,
    super.key,
  });

  final GamificacaoResumo resumo;
  final GamificacaoTierInfo tier;

  @override
  Widget build(BuildContext context) {
    final progress = (tier.progressoPct / 100).clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.gradientStart,
            AppColors.gradientMid,
            AppColors.gradientEnd,
          ],
        ),
        boxShadow: AppShadows.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TierBadgePill(tier: tier.nome),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.zap,
                      size: 13,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Multiplicador ${formatarMultiplicador(tier.multiplicador)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: EcoPointsIcon(size: 26, color: AppColors.gold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatarInteiroPtBr(resumo.saldoEcopoints)} EcoPoints',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        height: 1.08,
                        letterSpacing: -0.6,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Disponíveis para recompensas · não altera seu saldo Pix',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .82),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  tier.proximoNome == null
                      ? 'Nível máximo atingido (${formatarInteiroPtBr(resumo.ecopointsAcumulados)} pts acumulados)'
                      : 'Faltam ${formatarInteiroPtBr(tier.faltamPontos)} pts acumulados para ${tier.proximoNome}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${tier.progressoPct}%',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: .18),
              valueColor: const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
          if (tier.niveis.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < tier.niveis.length; i++) ...[
                  Expanded(child: _TierStepChip(nivel: tier.niveis[i])),
                  if (i < tier.niveis.length - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TierStepChip extends StatelessWidget {
  const _TierStepChip({required this.nivel});

  final GamificacaoNivel nivel;

  @override
  Widget build(BuildContext context) {
    final bg = nivel.atual
        ? Colors.white
        : nivel.alcancado
        ? Colors.white.withValues(alpha: .2)
        : Colors.white.withValues(alpha: .08);
    final fg = nivel.atual
        ? AppColors.primaryDark
        : nivel.alcancado
        ? Colors.white
        : Colors.white.withValues(alpha: .65);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            nivel.nome,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatarMultiplicador(nivel.multiplicador),
            style: TextStyle(
              color: nivel.atual
                  ? AppColors.primary
                  : fg.withValues(alpha: .9),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class GamificacaoCheckinCard extends StatelessWidget {
  const GamificacaoCheckinCard({
    required this.checkin,
    required this.processando,
    required this.onCheckin,
    super.key,
  });

  final GamificacaoCheckin checkin;
  final bool processando;
  final VoidCallback onCheckin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  LucideIcons.flame,
                  size: 20,
                  color: AppColors.goldText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Check-in diário',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    Text(
                      checkin.jaFezHoje
                          ? 'Volte amanhã para continuar sua sequência!'
                          : 'Entre todo dia para multiplicar seus EcoPoints',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${checkin.streakAtual}/7 dias',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < checkin.dias.length; i++) ...[
                Expanded(child: _DayPill(dia: checkin.dias[i])),
                if (i < checkin.dias.length - 1) const SizedBox(width: 5),
              ],
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              key: const Key('gamificacao_btn_checkin'),
              onPressed: checkin.jaFezHoje || processando ? null : onCheckin,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.secondary,
                disabledForegroundColor: AppColors.primaryDark,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: processando
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      checkin.jaFezHoje
                          ? LucideIcons.circleCheck
                          : LucideIcons.calendarCheck,
                      size: 18,
                    ),
              label: Text(
                checkin.jaFezHoje
                    ? 'Check-in de hoje concluído (+${checkin.recompensaHojeTotal} pts)'
                    : 'Fazer check-in de hoje (+${checkin.recompensaHojeTotal} EcoPoints)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({required this.dia});

  final GamificacaoDiaCheckin dia;

  @override
  Widget build(BuildContext context) {
    final bg = dia.concluido
        ? AppColors.primary
        : dia.atual
        ? AppColors.goldSoft
        : AppColors.backgroundAlt;
    final titleColor = dia.concluido
        ? Colors.white.withValues(alpha: .85)
        : dia.atual
        ? AppColors.goldText
        : AppColors.textLight;
    final valueColor = dia.concluido
        ? Colors.white
        : dia.atual
        ? AppColors.goldText
        : AppColors.textDark;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            'D${dia.dia}',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 4),
          if (dia.concluido)
            const Icon(LucideIcons.check, size: 15, color: Colors.white)
          else
            Text(
              '+${dia.pontosTotal}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
        ],
      ),
    );
  }
}
