import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/gamification/gamificacao_data.dart';
import 'gamificacao_hero_checkin.dart';

class HistoricoNiveisSheet extends StatelessWidget {
  const HistoricoNiveisSheet({
    required this.resumo,
    required this.tier,
    super.key,
  });

  final GamificacaoResumo resumo;
  final GamificacaoTierInfo tier;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Histórico de níveis',
              style: TextStyle(
                color: AppColors.textDark,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Seu nível acompanha os EcoPoints acumulados. Trocar pontos na loja mantém o nível conquistado.',
              style: TextStyle(
                color: AppColors.textLight,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _saldo('Acumulados', resumo.ecopointsAcumulados),
                  const SizedBox(height: 6),
                  _saldo('Usados na loja', resumo.ecopointsGastos),
                  const Divider(height: 20, color: AppColors.avatarBg),
                  _saldo('Disponíveis', resumo.saldoEcopoints, destaque: true),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final nivel in tier.niveis)
              if (nivel.alcancado || nivel.nome == tier.proximoNome)
                _MarcoNivel(nivel: nivel, faltam: tier.faltamPontos),
          ],
        ),
      ),
    ),
  );

  Widget _saldo(String nome, int pontos, {bool destaque = false}) =>
      OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        spacing: 8,
        children: [
          Text(
            nome,
            style: TextStyle(
              fontSize: 14,
              fontWeight: destaque ? FontWeight.w700 : FontWeight.w500,
              color: AppColors.primaryDark,
            ),
          ),
          Text(
            '${formatarInteiroPtBr(pontos)} pts',
            style: TextStyle(
              fontSize: destaque ? 17 : 14,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      );
}

class _MarcoNivel extends StatelessWidget {
  const _MarcoNivel({required this.nivel, required this.faltam});

  final GamificacaoNivel nivel;
  final int faltam;

  String get descricao {
    if (!nivel.alcancado) return 'Faltam ${formatarInteiroPtBr(faltam)} pts';
    if (nivel.minimo == 0) return 'Nível inicial';
    final data = nivel.alcancadoEm;
    if (data == null || data.isEmpty) return 'Data de conquista não registrada';
    final pontos = nivel.pontosAoAlcancar;
    final quando = AppFormatters.dataHoraTexto(data);
    return pontos == null
        ? quando
        : '$quando · ${formatarInteiroPtBr(pontos)} pts';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: nivel.atual ? AppColors.goldSoft : AppColors.canvas,
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              nivel.atual
                  ? LucideIcons.award
                  : nivel.alcancado
                  ? LucideIcons.check
                  : LucideIcons.lock,
              size: 19,
              color: nivel.atual
                  ? AppColors.goldText
                  : nivel.alcancado
                  ? AppColors.primary
                  : AppColors.textLight,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nivel.atual ? '${nivel.nome} · atual' : nivel.nome,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                descricao,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textLight,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
