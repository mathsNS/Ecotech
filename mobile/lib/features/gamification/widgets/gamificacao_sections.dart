import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/gamification/gamificacao_data.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/ecopoints_icon.dart';
import 'gamificacao_hero_checkin.dart';

class GamificacaoMissoesSection extends StatelessWidget {
  const GamificacaoMissoesSection({
    required this.missoes,
    required this.multiplicador,
    required this.codigoEmProcessamento,
    required this.onResgatar,
    super.key,
  });

  final List<GamificacaoMissao> missoes;
  final double multiplicador;
  final String? codigoEmProcessamento;
  final ValueChanged<GamificacaoMissao> onResgatar;

  @override
  Widget build(BuildContext context) {
    final ordenadas = [...missoes]
      ..sort((a, b) {
        int peso(GamificacaoMissao m) => m.pronta
            ? 0
            : m.resgatada
            ? 2
            : 1;
        return peso(a).compareTo(peso(b));
      });
    return Column(
      children: [
        for (final missao in ordenadas) ...[
          _MissaoCard(
            missao: missao,
            multiplicador: multiplicador,
            processando: codigoEmProcessamento == missao.codigo,
            onResgatar: () => onResgatar(missao),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _MissaoCard extends StatelessWidget {
  const _MissaoCard({
    required this.missao,
    required this.multiplicador,
    required this.processando,
    required this.onResgatar,
  });

  final GamificacaoMissao missao;
  final double multiplicador;
  final bool processando;
  final VoidCallback onResgatar;

  @override
  Widget build(BuildContext context) {
    final progress = (missao.progressoPct / 100).clamp(0.0, 1.0);
    final atualTxt = missao.atual is double && missao.atual % 1 != 0
        ? (missao.atual as double).toStringAsFixed(1).replaceAll('.', ',')
        : '${missao.atual.round()}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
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
                    Text(
                      missao.titulo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      missao.descricao,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: missao.resgatada
                      ? AppColors.secondary
                      : AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EcoPointsIcon(
                      size: 14,
                      color: missao.resgatada
                          ? AppColors.primary
                          : AppColors.goldText,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '+${missao.recompensaTotal}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: missao.resgatada
                            ? AppColors.primaryDark
                            : AppColors.goldText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: AppColors.secondary,
                    valueColor: AlwaysStoppedAnimation(
                      missao.resgatada
                          ? AppColors.textLight
                          : AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$atualTxt / ${missao.meta} ${missao.unidade}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textLight,
                ),
              ),
            ],
          ),
          if (missao.pronta || missao.resgatada || multiplicador > 1.0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (multiplicador > 1.0 && !missao.resgatada)
                  Expanded(
                    child: Text(
                      'Base ${missao.recompensaBase} × ${formatarMultiplicador(multiplicador)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (missao.resgatada)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.circleCheck,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Resgatada',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (missao.pronta)
                  FilledButton.icon(
                    key: Key('btn_resgatar_missao_${missao.codigo}'),
                    onPressed: processando ? null : onResgatar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    icon: processando
                        ? const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.gift, size: 15),
                    label: Text(
                      'Resgatar +${missao.recompensaTotal}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class GamificacaoLojaSection extends StatefulWidget {
  const GamificacaoLojaSection({
    required this.recompensas,
    required this.resgates,
    required this.saldoEcopoints,
    required this.codigoEmProcessamento,
    required this.onTrocar,
    super.key,
  });

  final List<GamificacaoRecompensa> recompensas;
  final List<GamificacaoResgate> resgates;
  final int saldoEcopoints;
  final String? codigoEmProcessamento;
  final ValueChanged<GamificacaoRecompensa> onTrocar;

  @override
  State<GamificacaoLojaSection> createState() => _GamificacaoLojaSectionState();
}

class _GamificacaoLojaSectionState extends State<GamificacaoLojaSection> {
  String _categoria = 'todas';

  @override
  Widget build(BuildContext context) {
    final filtradas = _categoria == 'todas'
        ? widget.recompensas
        : widget.recompensas.where((r) => r.categoria == _categoria).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in const [
                ('todas', 'Todas'),
                ('cupom', 'Cupons'),
                ('impacto', 'Impacto'),
                ('selo', 'Selos exclusivos'),
              ]) ...[
                _CategoryChip(
                  label: cat.$2,
                  active: _categoria == cat.$1,
                  onTap: () => setState(() => _categoria = cat.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final item in filtradas) ...[
          _RecompensaCard(
            item: item,
            saldo: widget.saldoEcopoints,
            processando: widget.codigoEmProcessamento == item.codigo,
            onTrocar: () => widget.onTrocar(item),
          ),
          const SizedBox(height: 12),
        ],
        if (widget.resgates.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'MEUS RESGATES',
            style: AppTextStyles.sectionEyebrow,
          ),
          const SizedBox(height: 10),
          for (final resgate in widget.resgates) ...[
            _ResgateRealizadoCard(resgate: resgate),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: onTap,
    scale: 0.96,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.background,
        borderRadius: BorderRadius.circular(999),
        boxShadow: AppShadows.subtle,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: active ? Colors.white : AppColors.textDark,
        ),
      ),
    ),
  );
}

class _RecompensaCard extends StatelessWidget {
  const _RecompensaCard({
    required this.item,
    required this.saldo,
    required this.processando,
    required this.onTrocar,
  });

  final GamificacaoRecompensa item;
  final int saldo;
  final bool processando;
  final VoidCallback onTrocar;

  @override
  Widget build(BuildContext context) {
    final (icon, bg, fg, tag) = switch (item.categoria) {
      'impacto' => (
        LucideIcons.trees,
        AppColors.secondary,
        AppColors.primary,
        'Impacto ambiental',
      ),
      'selo' => (
        LucideIcons.gem,
        const Color(0xFFF3ECFF),
        const Color(0xFF6B21A8),
        'Selo exclusivo',
      ),
      _ => (
        LucideIcons.ticket,
        AppColors.goldSoft,
        AppColors.goldText,
        'Cupom parceiro',
      ),
    };
    final faltam = item.custoEcopoints - saldo;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 22, color: fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 0.5,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.titulo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.descricao,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const EcoPointsIcon(size: 17, color: AppColors.gold),
              const SizedBox(width: 6),
              Text(
                '${formatarInteiroPtBr(item.custoEcopoints)} EcoPoints',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const Spacer(),
              if (item.jaResgatadaUnica)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.circleCheck,
                        size: 14,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Desbloqueado',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                )
              else
                FilledButton(
                  key: Key('btn_trocar_${item.codigo}'),
                  onPressed: item.podeResgatar && !processando
                      ? onTrocar
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  child: processando
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          item.podeResgatar
                              ? 'Trocar'
                              : 'Faltam ${formatarInteiroPtBr(faltam)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResgateRealizadoCard extends StatelessWidget {
  const _ResgateRealizadoCard({required this.resgate});

  final GamificacaoResgate resgate;

  @override
  Widget build(BuildContext context) {
    final dataFormatada = AppFormatters.dataHoraTexto(resgate.criadoEm);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.subtle,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              LucideIcons.badgeCheck,
              size: 19,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resgate.recompensaTitulo,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${resgate.codigoVoucher} · $dataFormatada',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textLight,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar código',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: resgate.codigoVoucher));
              AppToast.show(
                context,
                'Código ${resgate.codigoVoucher} copiado!',
                type: AppToastType.success,
              );
            },
            icon: const Icon(
              LucideIcons.copy,
              size: 18,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class GamificacaoConquistasSection extends StatelessWidget {
  const GamificacaoConquistasSection({required this.conquistas, super.key});

  final List<GamificacaoConquista> conquistas;

  @override
  Widget build(BuildContext context) {
    final desbloqueadas = conquistas.where((c) => c.desbloqueada).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppShadows.subtle,
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.award, size: 19, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$desbloqueadas de ${conquistas.length} conquistas desbloqueadas',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 480 ? 3 : 2;
            final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final conquista in conquistas)
                  SizedBox(
                    width: width,
                    child: _ConquistaTile(conquista: conquista),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ConquistaTile extends StatelessWidget {
  const _ConquistaTile({required this.conquista});

  final GamificacaoConquista conquista;

  @override
  Widget build(BuildContext context) {
    final icon = switch (conquista.icone) {
      'leaf' => LucideIcons.leaf,
      'shield' => LucideIcons.shieldCheck,
      'star' => LucideIcons.star,
      'flame' => LucideIcons.flame,
      'crown' => LucideIcons.crown,
      'gem' => LucideIcons.gem,
      'trophy' => LucideIcons.trophy,
      _ => LucideIcons.award,
    };
    final active = conquista.desbloqueada;
    final bgIcon = active
        ? (conquista.exclusiva ? const Color(0xFFF3ECFF) : AppColors.secondary)
        : AppColors.backgroundAlt;
    final fgIcon = active
        ? (conquista.exclusiva ? const Color(0xFF6B21A8) : AppColors.primary)
        : AppColors.textLight;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
        boxShadow: active ? AppShadows.card : AppShadows.subtle,
      ),
      child: Opacity(
        opacity: active ? 1.0 : 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: bgIcon,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: fgIcon),
                ),
                const Spacer(),
                Icon(
                  active ? LucideIcons.circleCheck : LucideIcons.lock,
                  size: 16,
                  color: active ? AppColors.primary : AppColors.textLight,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              conquista.titulo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              conquista.descricao,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: AppColors.textLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GamificacaoRankingSection extends StatelessWidget {
  const GamificacaoRankingSection({required this.ranking, super.key});

  final GamificacaoRanking ranking;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  LucideIcons.trophy,
                  size: 21,
                  color: AppColors.goldText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ranking.minhaPosicao != null
                          ? 'Você está em #${ranking.minhaPosicao} de ${ranking.totalParticipantes}'
                          : 'Ranking comunitário',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${ranking.periodoLabel} · Nomes abreviados por privacidade',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (ranking.itens.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppShadows.subtle,
            ),
            child: const Text(
              'Ainda não há participantes no ranking deste período.',
              style: TextStyle(color: AppColors.textLight),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
              boxShadow: AppShadows.card,
            ),
            child: Column(
              children: [
                for (var i = 0; i < ranking.itens.length; i++) ...[
                  _RankingRow(item: ranking.itens[i]),
                  if (i < ranking.itens.length - 1)
                    const Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: AppColors.divider,
                    ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({required this.item});

  final GamificacaoRankingItem item;

  @override
  Widget build(BuildContext context) {
    final medalBg = switch (item.posicao) {
      1 => const Color(0xFFFEF3C7),
      2 => const Color(0xFFF1F5F9),
      3 => const Color(0xFFFFEDD5),
      _ => AppColors.backgroundAlt,
    };
    final medalFg = switch (item.posicao) {
      1 => const Color(0xFFB45309),
      2 => const Color(0xFF475569),
      3 => const Color(0xFFC2410C),
      _ => AppColors.textLight,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: item.ehVoce ? AppColors.secondary.withValues(alpha: .65) : null,
        borderRadius: BorderRadius.circular(item.ehVoce ? 14 : 0),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: medalBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                '#${item.posicao}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: medalFg,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.ehVoce ? '${item.nome} (Você)' : item.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: item.ehVoce
                              ? AppColors.primaryDark
                              : AppColors.textDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '· ${item.tier}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${AppFormatters.numero(item.pesoKg)} kg reciclados · ${item.descartes} descartes',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EcoPointsIcon(size: 14, color: AppColors.gold),
              const SizedBox(width: 4),
              Text(
                formatarInteiroPtBr(item.pontosAcumulados),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
