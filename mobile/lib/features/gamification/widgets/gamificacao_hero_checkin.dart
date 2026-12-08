import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/gamification/gamificacao_data.dart';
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
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1F6E45),
            AppColors.primary,
            Color(0xFF14462B),
          ],
        ),
        boxShadow: AppShadows.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EcoPointsIcon(size: 16, color: AppColors.gold),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Saldo de EcoPoints',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .78),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${tier.nome} · ${formatarMultiplicador(tier.multiplicador)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatarInteiroPtBr(resumo.saldoEcopoints),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  height: 1.04,
                  letterSpacing: -1.2,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'pts',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .72),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Troque por recompensas · separado do saldo Pix',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .68),
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 20),
          Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: .12),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  tier.proximoNome == null
                      ? 'Nível máximo · ${formatarInteiroPtBr(resumo.ecopointsAcumulados)} pts acumulados'
                      : 'Faltam ${formatarInteiroPtBr(tier.faltamPontos)} pts para ${tier.proximoNome}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .82),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${tier.progressoPct}%',
                style: TextStyle(
                  color: AppColors.gold.withValues(alpha: .95),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: .16),
              valueColor: const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
          if (tier.niveis.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                for (final nivel in tier.niveis)
                  Expanded(child: _TierTrackLabel(nivel: nivel)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TierTrackLabel extends StatelessWidget {
  const _TierTrackLabel({required this.nivel});

  final GamificacaoNivel nivel;

  @override
  Widget build(BuildContext context) {
    final ativo = nivel.atual;
    final alcancado = nivel.alcancado;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: ativo ? 8 : 6,
          height: ativo ? 8 : 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ativo
                ? AppColors.gold
                : alcancado
                ? Colors.white.withValues(alpha: .82)
                : Colors.white.withValues(alpha: .26),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          nivel.nome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: ativo
                ? Colors.white
                : alcancado
                ? Colors.white.withValues(alpha: .78)
                : Colors.white.withValues(alpha: .46),
            fontSize: 11.5,
            fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          formatarMultiplicador(nivel.multiplicador),
          style: TextStyle(
            color: ativo
                ? AppColors.gold
                : Colors.white.withValues(alpha: alcancado ? .58 : .36),
            fontSize: 10.5,
            fontWeight: ativo ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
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
            children: [
              const Icon(
                LucideIcons.flame,
                size: 19,
                color: AppColors.goldText,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Check-in diário',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              Text(
                '${checkin.streakAtual}/7 dias',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            checkin.jaFezHoje
                ? 'Presença registrada hoje. Volte amanhã para manter a sequência.'
                : 'Registre presença todo dia para acumular bônus crescentes.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textLight,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (final dia in checkin.dias)
                Expanded(child: _DayCircle(dia: dia)),
            ],
          ),
          const SizedBox(height: 18),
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
                      size: 17,
                    ),
              label: Text(
                checkin.jaFezHoje
                    ? 'Check-in realizado (+${checkin.recompensaHojeTotal} pts)'
                    : 'Fazer check-in (+${checkin.recompensaHojeTotal} pts)',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayCircle extends StatelessWidget {
  const _DayCircle({required this.dia});

  final GamificacaoDiaCheckin dia;

  @override
  Widget build(BuildContext context) {
    final bg = dia.concluido
        ? AppColors.primary
        : dia.atual
        ? AppColors.goldSoft
        : AppColors.backgroundAlt;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg,
          ),
          child: Center(
            child: dia.concluido
                ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
                : Text(
                    '+${dia.pontosTotal}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: dia.atual
                          ? AppColors.goldText
                          : AppColors.textLight,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'D${dia.dia}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: dia.atual || dia.concluido
                ? FontWeight.w600
                : FontWeight.w400,
            color: dia.atual
                ? AppColors.textDark
                : AppColors.textLight,
          ),
        ),
      ],
    );
  }
}
