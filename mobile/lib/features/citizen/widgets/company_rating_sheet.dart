import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/citizen/citizen_data.dart';
import '../../../shared/widgets/app_motion.dart';

/// Critérios específicos de avaliação para coleta domiciliar vs entrega em ponto.
List<(String chave, String rotulo)> criteriosPorModalidade(String? tipoColeta) {
  if (tipoColeta == 'entrega_ponto') {
    return const [
      ('organizacao_ponto', 'Organização do ponto de coleta'),
      ('rapidez_atendimento', 'Rapidez no atendimento presencial'),
      ('transparencia_peso', 'Transparência na pesagem'),
    ];
  }
  return const [
    ('pontualidade', 'Pontualidade na retirada em casa'),
    ('atendimento_coletor', 'Educação e atendimento do coletor'),
    ('transparencia_peso', 'Transparência na pesagem'),
  ];
}

typedef CompanyRatingPayload = ({
  int nota,
  Map<String, int> criterios,
  String comentario,
});

/// Bottom sheet de avaliação da empresa adaptado à modalidade do descarte.
Future<CompanyRatingPayload?> showCompanyRatingSheet(
  BuildContext context, {
  required String empresaNome,
  required String? tipoColeta,
}) => showModalBottomSheet<CompanyRatingPayload>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) =>
      _CompanyRatingSheet(empresaNome: empresaNome, tipoColeta: tipoColeta),
);

class _CompanyRatingSheet extends StatefulWidget {
  const _CompanyRatingSheet({
    required this.empresaNome,
    required this.tipoColeta,
  });

  final String empresaNome;
  final String? tipoColeta;

  @override
  State<_CompanyRatingSheet> createState() => _CompanyRatingSheetState();
}

class _CompanyRatingSheetState extends State<_CompanyRatingSheet> {
  final _comentario = TextEditingController();
  int _nota = 5;
  late final List<(String, String)> _criterios;
  late final Map<String, int> _notasCriterios;

  bool get _ehPonto => widget.tipoColeta == 'entrega_ponto';

  @override
  void initState() {
    super.initState();
    _criterios = criteriosPorModalidade(widget.tipoColeta);
    _notasCriterios = {for (final c in _criterios) c.$1: 5};
  }

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _ehPonto ? LucideIcons.mapPin : LucideIcons.truck,
                  color: AppColors.goldText,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ehPonto
                          ? 'Avalie a entrega no ponto'
                          : 'Avalie a coleta em casa',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.empresaNome,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppShadows.subtle,
            ),
            child: Column(
              children: [
                const Text(
                  'NOTA GERAL DO ATENDIMENTO',
                  style: AppTextStyles.sectionEyebrow,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var s = 1; s <= 5; s++)
                      IconButton(
                        key: Key('avaliacao_estrela_geral_$s'),
                        onPressed: () => setState(() => _nota = s),
                        icon: Icon(
                          s <= _nota
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 34,
                          color: s <= _nota
                              ? AppColors.goldText
                              : AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final item in _criterios) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.$2,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var s = 1; s <= 5; s++)
                        GestureDetector(
                          onTap: () =>
                              setState(() => _notasCriterios[item.$1] = s),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Icon(
                              s <= (_notasCriterios[item.$1] ?? 5)
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 20,
                              color: s <= (_notasCriterios[item.$1] ?? 5)
                                  ? AppColors.goldText
                                  : AppColors.textMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          TextField(
            key: const Key('avaliacao_comentario_input'),
            controller: _comentario,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Comentário (opcional)',
              hintText: 'Conte como foi sua experiência...',
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            key: const Key('avaliacao_enviar_btn'),
            onPressed: () => Navigator.pop(context, (
              nota: _nota,
              criterios: Map<String, int>.from(_notasCriterios),
              comentario: _comentario.text.trim(),
            )),
            icon: const Icon(LucideIcons.send, size: 17),
            label: const Text('Enviar avaliação'),
          ),
        ],
      ),
    ),
  );
}

/// Card exibido nos detalhes da solicitação finalizada (convite ou resumo da avaliação).
class CompanyRatingCard extends StatelessWidget {
  const CompanyRatingCard({
    required this.dados,
    required this.enviando,
    required this.onAvaliar,
    super.key,
  });

  final SolicitacaoDetalhesData dados;
  final bool enviando;
  final VoidCallback onAvaliar;

  @override
  Widget build(BuildContext context) {
    final avaliacao = dados.avaliacaoEmpresa;
    final ehPonto = dados.tipoColeta == 'entrega_ponto';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: avaliacao == null ? AppColors.goldSoft : AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: avaliacao == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.star,
                        size: 19,
                        color: AppColors.goldText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ehPonto
                                ? 'Como foi a entrega no ponto?'
                                : 'Como foi a coleta em casa?',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Avalie ${dados.empresa ?? 'a empresa parceira'} para ajudar outros cidadãos.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.goldText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppTapScale(
                  key: const Key('solicitacao_abrir_avaliacao_btn'),
                  onTap: enviando ? null : onAvaliar,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: enviando
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Avaliar empresa',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SUA AVALIAÇÃO',
                  style: AppTextStyles.sectionEyebrow,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var s = 1; s <= 5; s++)
                      Icon(
                        s <= avaliacao.nota
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 20,
                        color: s <= avaliacao.nota
                            ? AppColors.goldText
                            : AppColors.textMuted,
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${avaliacao.nota}/5 · ${ehPonto ? 'Entrega em ponto' : 'Coleta em casa'}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                if (avaliacao.comentario.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '"${avaliacao.comentario}"',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textLight,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
