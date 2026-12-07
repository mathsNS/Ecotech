import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/company/company_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/dashboard_header.dart';
import '../operations/operations_widgets.dart';
import 'company_controller.dart';
import 'widgets/company_navigation.dart';
import 'widgets/company_states.dart';
import 'widgets/opportunities_header.dart';

class OportunidadesEmpresaScreen extends ConsumerWidget {
  const OportunidadesEmpresaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(oportunidadesEmpresaProvider);
    final usuario = ref.watch(authControllerProvider).valueOrNull;
    return AppBackScope(
      child: Scaffold(
        backgroundColor: operationsBackground,
        appBar: EcoTechDashboardHeader(
          name: usuario?.nome ?? 'EcoTech',
        ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.invalidate(oportunidadesEmpresaProvider),
        ),
        data: (oportunidades) => RefreshIndicator(
          onRefresh: () => ref.refresh(oportunidadesEmpresaProvider.future),
          child: oportunidades.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    const OpportunitiesHeader(),
                    CompanyEmpty(
                      message: 'Nenhuma oportunidade ativa agora. Verifique se suas bases estão ativas e atualize novamente em instantes.',
                      action: OutlinedButton.icon(
                        onPressed: () => context.push('/empresa/bases'),
                        icon: const Icon(Icons.warehouse_outlined),
                        label: const Text('Revisar bases'),
                      ),
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    const OpportunitiesHeader(),
                    ...oportunidades.map(
                      (item) => _OportunidadeCard(oportunidade: item),
                    ),
                  ],
                ),
        ),
      ),
      bottomNavigationBar: const CompanyNavigation(selectedIndex: 2),
      ),
    );
  }
}

class _OportunidadeCard extends ConsumerStatefulWidget {
  const _OportunidadeCard({required this.oportunidade});

  final OportunidadeData oportunidade;

  @override
  ConsumerState<_OportunidadeCard> createState() => _OportunidadeCardState();
}

class _OportunidadeCardState extends ConsumerState<_OportunidadeCard> {
  bool _processando = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.oportunidade;
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      color: Colors.white,
      elevation: 1,
      shadowColor: const Color(0x22000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(height: 5, color: AppColors.primary),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Tooltip(
                        message:
                            'Base indicada: ${item.baseNome}. O endereço e o contato serão liberados somente após o aceite.',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: operationsSoftGreen,
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: const Text(
                            'Nova oportunidade',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${AppFormatters.numero(item.distanciaKm)} km',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  item.categorias.isEmpty
                      ? 'Eletrônicos'
                      : item.categorias.map(_capitalizar).join(', '),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    color: operationsDark,
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, color: operationsBorder),
                const SizedBox(height: 20),
                _InfoLinha(
                  icon: Icons.scale_outlined,
                  label: 'Peso estimado',
                  value: '${AppFormatters.numero(item.pesoEstimadoKg)} kg',
                ),
                _InfoLinha(
                  icon: Icons.calendar_today_outlined,
                  label: 'Janela solicitada',
                  value: AppFormatters.dataHoraTexto(item.agendadaPara),
                ),
                _InfoLinha(
                  icon: Icons.schedule_outlined,
                  label: 'Responder até',
                  value: AppFormatters.dataHoraTexto(item.expiraEm),
                  destaque: true,
                ),
                if (item.pisoMinimoReais > 0)
                  _InfoLinha(
                    icon: Icons.payments_outlined,
                    label: 'Piso mínimo ao cidadão',
                    value: AppFormatters.moeda(item.pisoMinimoReais),
                  ),
                if (item.taxaFixaReais > 0)
                  _InfoLinha(
                    icon: Icons.receipt_long_outlined,
                    label: 'Taxa fixa EcoTech',
                    value: AppFormatters.moeda(item.taxaFixaReais),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _processando ? null : _aceitar,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: operationsDeepGreen,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 15,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: _processando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check, size: 19),
                        label: const Text(
                          'Aceitar coleta',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _processando ? null : _recusar,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: operationsDark,
                          backgroundColor: operationsBackground,
                          side: const BorderSide(color: operationsBorder),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 15,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: const Icon(Icons.close, size: 19),
                        label: const Text(
                          'Recusar',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<double?> _coletarValorProposto() => showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PropostaPreContatoSheet(oportunidade: widget.oportunidade),
  );

  Future<void> _aceitar() async {
    double? valorProposto;
    if (widget.oportunidade.pisoMinimoReais > 0) {
      valorProposto = await _coletarValorProposto();
      if (valorProposto == null || !mounted) return;
    }
    setState(() => _processando = true);
    try {
      final aceite = await ref
          .read(companyRepositoryProvider)
          .aceitarOportunidade(
            widget.oportunidade.id,
            valorProposto: valorProposto,
          );
      ref.invalidate(oportunidadesEmpresaProvider);
      ref.invalidate(dashboardControllerProvider);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: AppColors.successSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.successText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Coleta aceita',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: Text(
                    'Contato: ${aceite.nomeContato}\n'
                    'Endereço: ${aceite.endereco}\n'
                    'Agendamento: ${AppFormatters.dataHoraTexto(aceite.dataAgendamento)}'
                    '${aceite.valorPropostoReais != null ? '\nProposta registrada: ${AppFormatters.moeda(aceite.valorPropostoReais!)}' : ''}',
                    style: const TextStyle(height: 1.55),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Fechar'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          context.push(
                            '/empresa/operacoes/${aceite.solicitacaoId}',
                          );
                        },
                        child: const Text('Ver solicitação'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      _mensagemErro(error);
      ref.invalidate(oportunidadesEmpresaProvider);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _recusar() async {
    final controller = TextEditingController();
    final confirmar = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final inset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, inset + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Recusar oportunidade',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'A solicitação será repassada automaticamente para a próxima empresa elegível.',
                  style: TextStyle(fontSize: 13, color: AppColors.textLight),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Motivo (opcional)',
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetContext, false),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(sheetContext, true),
                        child: const Text('Confirmar recusa'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    final motivo = controller.text.trim();
    controller.dispose();
    if (confirmar != true || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(companyRepositoryProvider)
          .recusarOportunidade(widget.oportunidade.id, motivo: motivo);
      ref.invalidate(oportunidadesEmpresaProvider);
    } catch (error) {
      _mensagemErro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  void _mensagemErro(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is ApiException
              ? error.mensagem
              : 'Não foi possível concluir a operação.',
        ),
        backgroundColor: AppColors.error,
      ),
    );
  }

  static String _capitalizar(String valor) =>
      valor.isEmpty ? valor : '${valor[0].toUpperCase()}${valor.substring(1)}';
}

class _InfoLinha extends StatelessWidget {
  const _InfoLinha({
    required this.icon,
    required this.label,
    required this.value,
    this.destaque = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool destaque;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final valor = Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: destaque ? const Color(0xFFE30620) : operationsDark,
          ),
        );
        final titulo = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: operationsMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: operationsMuted),
              ),
            ),
          ],
        );
        if (constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(14) > 18) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titulo,
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerRight, child: valor),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: titulo),
            const SizedBox(width: 8),
            Flexible(child: valor),
          ],
        );
      },
    ),
  );
}

class _PropostaPreContatoSheet extends StatefulWidget {
  const _PropostaPreContatoSheet({required this.oportunidade});

  final OportunidadeData oportunidade;

  @override
  State<_PropostaPreContatoSheet> createState() =>
      _PropostaPreContatoSheetState();
}

class _PropostaPreContatoSheetState extends State<_PropostaPreContatoSheet> {
  late final TextEditingController _controller;
  String? _erroLocal;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.oportunidade.pisoMinimoReais
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.oportunidade;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, inset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Proposta pré-contato',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Informe o valor estimado de repasse ao cidadão antes de liberar o contato. '
              'Piso mínimo: ${AppFormatters.moeda(item.pisoMinimoReais)}'
              '${item.taxaFixaReais > 0 ? ' · Taxa fixa: ${AppFormatters.moeda(item.taxaFixaReais)}' : ''}.',
              style: const TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('proposta_valor_input'),
              controller: _controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Valor proposto ao cidadão (R\$)',
                prefixText: 'R\$ ',
                errorText: _erroLocal,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    key: const Key('proposta_confirmar_btn'),
                    onPressed: () {
                      final parsed = double.tryParse(
                        _controller.text.trim().replaceAll(',', '.'),
                      );
                      if (parsed == null ||
                          parsed + 0.001 < item.pisoMinimoReais) {
                        setState(() {
                          _erroLocal =
                              'Informe ao menos ${AppFormatters.moeda(item.pisoMinimoReais)}.';
                        });
                        return;
                      }
                      Navigator.pop(context, parsed);
                    },
                    child: const Text('Confirmar e aceitar'),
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
