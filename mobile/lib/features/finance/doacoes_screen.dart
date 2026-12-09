import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/finance/doacao_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_states.dart';
import '../../shared/widgets/ecopoints_icon.dart';
import '../communication/communication_controller.dart';
import '../dashboard/dashboard_controller.dart';
import '../gamification/gamificacao_controller.dart';
import 'finance_controller.dart';

class DoacoesScreen extends ConsumerStatefulWidget {
  const DoacoesScreen({super.key});

  @override
  ConsumerState<DoacoesScreen> createState() => _DoacoesScreenState();
}

class _DoacoesScreenState extends ConsumerState<DoacoesScreen> {
  Future<void> _abrirDoacaoSheet(
    CausaDoacaoData causa,
    PainelDoacoesData painel,
  ) async {
    final resultado = await showModalBottomSheet<DoacaoResultadoData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _DoarCausaSheet(
        causa: causa,
        saldoDisponivel: painel.saldoDisponivel,
        valorMinimo: painel.valorMinimo,
        onConfirmar: (valor, idCliente) => ref
            .read(financeRepositoryProvider)
            .realizarDoacao(
              causa: causa.codigo,
              valor: valor,
              idCliente: idCliente,
            ),
      ),
    );
    if (resultado == null || !mounted) return;
    ref.invalidate(doacoesProvider);
    ref.invalidate(carteiraProvider);
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(gamificacaoControllerProvider);
    ref.invalidate(notificacoesProvider);
    ref.invalidate(badgesProvider);
    await _mostrarComprovante(resultado.doacao);
  }

  Future<void> _mostrarComprovante(DoacaoData doacao) => showDialog<void>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Row(
        children: [
          Icon(LucideIcons.heartHandshake, color: AppColors.primary, size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Doação confirmada!',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppFormatters.moeda(doacao.valor),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            doacao.causaTitulo,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
            ),
          ),
          Text(
            doacao.organizacao,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textLight),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const EcoPointsIcon(size: 16, color: AppColors.gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '+${doacao.ecopointsBonus} EcoPoints creditados como bônus',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Protocolo: ${doacao.protocolo}',
                    style: AppTextStyles.monoId.copyWith(
                      fontSize: 12.5,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copiar protocolo',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: doacao.protocolo));
                    AppToast.show(
                      context,
                      'Protocolo copiado!',
                      type: AppToastType.success,
                    );
                  },
                  icon: const Icon(
                    LucideIcons.copy,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogCtx),
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final asyncPainel = ref.watch(doacoesProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Doações',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: asyncPainel.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) => AppErrorState(
            error: erro,
            fallbackMessage: 'Não foi possível carregar o painel de doações.',
            onRetry: () => ref.invalidate(doacoesProvider),
          ),
          data: (painel) => RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => ref.refresh(doacoesProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DoacaoResumoCard(painel: painel),
                        const SizedBox(height: 22),
                        const Text(
                          'CAUSAS PARCEIRAS',
                          style: AppTextStyles.sectionEyebrow,
                        ),
                        const SizedBox(height: 10),
                        for (final causa in painel.causas) ...[
                          _CausaCard(
                            causa: causa,
                            podeDoar:
                                painel.saldoDisponivel >= painel.valorMinimo,
                            onDoar: () => _abrirDoacaoSheet(causa, painel),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (painel.historico.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'MINHAS DOAÇÕES',
                            style: AppTextStyles.sectionEyebrow,
                          ),
                          const SizedBox(height: 10),
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: AppShadows.card,
                            ),
                            child: Column(
                              children: [
                                for (
                                  var i = 0;
                                  i < painel.historico.length;
                                  i++
                                ) ...[
                                  _DoacaoHistoricoRow(
                                    doacao: painel.historico[i],
                                    onTap: () => _mostrarComprovante(
                                      painel.historico[i],
                                    ),
                                  ),
                                  if (i < painel.historico.length - 1)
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
                      ],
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

class _DoacaoResumoCard extends StatelessWidget {
  const _DoacaoResumoCard({required this.painel});

  final PainelDoacoesData painel;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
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
        Text(
          'Saldo disponível para doar',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .78),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AppFormatters.moeda(painel.saldoDisponivel),
          key: const Key('doacoes_saldo_disponivel'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 34,
            height: 1.05,
            letterSpacing: -1.0,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'A partir de ${AppFormatters.moeda(painel.valorMinimo)} · ${painel.regraBonus}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .74),
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 18),
        Divider(
          height: 1,
          thickness: 1,
          color: Colors.white.withValues(alpha: .14),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Arrecadado pela comunidade',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .72),
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    AppFormatters.moeda(painel.resumo.totalComunidade),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Você já doou',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .72),
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    AppFormatters.moeda(painel.resumo.meuTotalDoado),
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _CausaCard extends StatelessWidget {
  const _CausaCard({
    required this.causa,
    required this.podeDoar,
    required this.onDoar,
  });

  final CausaDoacaoData causa;
  final bool podeDoar;
  final VoidCallback onDoar;

  @override
  Widget build(BuildContext context) {
    final icon = switch (causa.icone) {
      'laptop' => LucideIcons.laptop,
      'trees' => LucideIcons.trees,
      'book_open' => LucideIcons.bookOpen,
      _ => LucideIcons.heartHandshake,
    };
    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 20, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      causa.organizacao,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      causa.titulo,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      causa.descricao,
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Comunidade: ${AppFormatters.moeda(causa.totalArrecadado)} (${causa.totalDoacoes})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textLight,
                  ),
                ),
              ),
              FilledButton(
                key: Key('btn_doar_${causa.codigo}'),
                onPressed: podeDoar ? onDoar : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                ),
                child: const Text(
                  'Doar',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DoacaoHistoricoRow extends StatelessWidget {
  const _DoacaoHistoricoRow({required this.doacao, required this.onTap});

  final DoacaoData doacao;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final origemLabel = doacao.origem == 'saque_pix'
        ? 'Via saque Pix'
        : 'Via carteira';
    final statusLabel = doacao.status == 'repassada'
        ? 'Repassada'
        : 'Confirmada';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doacao.causaTitulo,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${doacao.protocolo} · $origemLabel · ${AppFormatters.dataHoraTexto(doacao.criadoEm)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AppFormatters.moeda(doacao.valor),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                Text(
                  '$statusLabel · +${doacao.ecopointsBonus} pts',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DoarCausaSheet extends StatefulWidget {
  const _DoarCausaSheet({
    required this.causa,
    required this.saldoDisponivel,
    required this.valorMinimo,
    required this.onConfirmar,
  });

  final CausaDoacaoData causa;
  final double saldoDisponivel;
  final double valorMinimo;
  final Future<DoacaoResultadoData> Function(double valor, String idCliente)
  onConfirmar;

  @override
  State<_DoarCausaSheet> createState() => _DoarCausaSheetState();
}

class _DoarCausaSheetState extends State<_DoarCausaSheet> {
  final _valorCtrl = TextEditingController();
  final _idCliente = 'doa-${DateTime.now().microsecondsSinceEpoch}';
  bool _enviando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    final sugestao = widget.saldoDisponivel >= 10
        ? 10.0
        : widget.saldoDisponivel;
    _valorCtrl.text = sugestao.toStringAsFixed(2).replaceAll('.', ',');
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    super.dispose();
  }

  double? get _valorAtual =>
      double.tryParse(_valorCtrl.text.trim().replaceAll(',', '.'));

  Future<void> _confirmar() async {
    final valor = _valorAtual;
    if (valor == null || !valor.isFinite || valor < widget.valorMinimo) {
      setState(
        () => _erro =
            'Informe um valor a partir de ${AppFormatters.moeda(widget.valorMinimo)}.',
      );
      return;
    }
    if (valor > widget.saldoDisponivel + 0.001) {
      setState(
        () => _erro =
            'Valor acima do saldo disponível (${AppFormatters.moeda(widget.saldoDisponivel)}).',
      );
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final res = await widget.onConfirmar(valor, _idCliente);
      if (!mounted) return;
      Navigator.pop(context, res);
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível concluir a doação agora.');
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valorValido = (_valorAtual ?? 0).clamp(0, widget.saldoDisponivel);
    final bonus = valorValido >= widget.valorMinimo
        ? (valorValido * 5).round().clamp(5, 999999)
        : 0;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.causa.organizacao,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              widget.causa.titulo,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in [5.0, 10.0, 25.0])
                  if (widget.saldoDisponivel >= v)
                    ChoiceChip(
                      label: Text(AppFormatters.moeda(v)),
                      selected: (_valorAtual ?? 0) == v,
                      showCheckmark: false,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.canvas,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: (_valorAtual ?? 0) == v
                            ? Colors.white
                            : AppColors.textDark,
                      ),
                      onSelected: (_) => setState(
                        () => _valorCtrl.text = v
                            .toStringAsFixed(2)
                            .replaceAll('.', ','),
                      ),
                    ),
                ChoiceChip(
                  label: Text(
                    'Tudo (${AppFormatters.moeda(widget.saldoDisponivel)})',
                  ),
                  selected:
                      ((_valorAtual ?? 0) - widget.saldoDisponivel).abs() <
                      0.01,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.canvas,
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color:
                        ((_valorAtual ?? 0) - widget.saldoDisponivel).abs() <
                            0.01
                        ? Colors.white
                        : AppColors.textDark,
                  ),
                  onSelected: (_) => setState(
                    () => _valorCtrl.text = widget.saldoDisponivel
                        .toStringAsFixed(2)
                        .replaceAll('.', ','),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('doacao_input_valor'),
              controller: _valorCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => _erro = null),
              decoration: InputDecoration(
                labelText: 'Valor da doação (R\$)',
                prefixText: 'R\$ ',
                helperText:
                    'Saldo disponível: ${AppFormatters.moeda(widget.saldoDisponivel)}',
              ),
            ),
            if (bonus > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const EcoPointsIcon(size: 16, color: AppColors.gold),
                  const SizedBox(width: 7),
                  Text(
                    'Você receberá +$bonus EcoPoints de bônus',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 10),
              Text(
                _erro!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.error),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                key: const Key('doacao_btn_confirmar'),
                onPressed: _enviando ? null : _confirmar,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _enviando
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Confirmar doação',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
