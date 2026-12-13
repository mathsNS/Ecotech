import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/admin/admin_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_states.dart';
import '../communication/widgets/communication_actions.dart';
import '../company/widgets/company_states.dart';
import 'admin_controller.dart';
import 'widgets/admin_navigation.dart';

class OverridesAdminScreen extends ConsumerStatefulWidget {
  const OverridesAdminScreen({super.key});

  @override
  ConsumerState<OverridesAdminScreen> createState() => _OverridesAdminScreenState();
}

class _OverridesAdminScreenState extends ConsumerState<OverridesAdminScreen> {
  String? _processando;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(overridesAdminProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: AppBar(
          backgroundColor: AppColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Overrides pendentes',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
          ),
          actions: const [CommunicationActions()],
        ),
        bottomNavigationBar: const AdminNavigation(selectedIndex: 3),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => CompanyError(
            error: error,
            onRetry: () => ref.invalidate(overridesAdminProvider),
          ),
          data: (itens) => RefreshIndicator(
            onRefresh: () => ref.refresh(overridesAdminProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 124),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ResumoOverride(itens.length),
                        const SizedBox(height: 14),
                        if (itens.isEmpty)
                          const CompanyEmpty(
                            message: 'Nenhum override aguardando decisão.',
                          )
                        else
                          ...itens.map(
                            (item) => _OverrideCard(
                              item,
                              processando: _processando == item.solicitacaoId,
                              onAprovar: () => _decidir(item, 'aprovar'),
                              onRejeitar: () => _decidir(item, 'rejeitar'),
                            ),
                          ),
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

  Future<void> _decidir(OverrideAdminData item, String decisao) async {
    final aprovar = decisao == 'aprovar';
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(aprovar ? 'Aprovar override' : 'Rejeitar override'),
        content: Text(
          aprovar
              ? 'Confirmar o valor proposto de ${AppFormatters.moeda(item.valorProposto)}?'
              : 'Rejeitar a proposta e aplicar ${AppFormatters.moeda(item.valorRecalculado)}?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(aprovar ? 'Aprovar' : 'Rejeitar')),
        ],
      ),
    );
    if (confirmar != true) return;
    setState(() => _processando = item.solicitacaoId);
    try {
      await ref
          .read(adminRepositoryProvider)
          .decidirOverride(item.solicitacaoId, decisao);
      if (mounted) {
        ref.invalidate(overridesAdminProvider);
        AppToast.show(
          context,
          aprovar ? 'Override aprovado.' : 'Override rejeitado.',
          type: AppToastType.success,
        );
      }
    } catch (error) {
      if (mounted) {
        AppToast.show(
          context,
          error is ApiException
              ? error.mensagem
              : 'Não foi possível registrar a decisão.',
          type: AppToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _processando = null);
    }
  }
}

class _ResumoOverride extends StatelessWidget {
  const _ResumoOverride(this.total);
  final int total;
  @override
  Widget build(BuildContext context) {
    final pendente = total > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pendente ? AppColors.warningSoft : AppColors.successSoft,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.subtle,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              pendente ? LucideIcons.clockAlert : LucideIcons.circleCheck,
              size: 20,
              color: pendente ? AppColors.warningText : AppColors.successText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$total aguardando aprovação',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: pendente ? AppColors.warningText : AppColors.successText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverrideCard extends StatelessWidget {
  const _OverrideCard(
    this.item, {
    required this.processando,
    required this.onAprovar,
    required this.onRejeitar,
  });
  final OverrideAdminData item;
  final bool processando;
  final VoidCallback onAprovar;
  final VoidCallback onRejeitar;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '#${item.solicitacaoId.substring(0, 8)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
            Text(
              AppFormatters.dataHoraTexto(item.dataCriacao),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _Linha('Cidadão', item.cidadao),
        _Linha('Empresa', item.empresa),
        _Linha('Estado declarado', item.estadoProduto.replaceAll('_', ' ')),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppShadows.subtle,
          ),
          child: Column(
            children: [
              _Linha('Valor base', AppFormatters.moeda(item.valorBase)),
              _Linha('Mínimo sucata', AppFormatters.moeda(item.valorMinimo)),
              _Linha(
                'Limite automático',
                AppFormatters.moeda(item.limiteOverride),
              ),
              _Linha(
                'Valor proposto',
                AppFormatters.moeda(item.valorProposto),
                destaque: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('JUSTIFICATIVA', style: AppTextStyles.sectionEyebrow),
        const SizedBox(height: 4),
        Text(
          item.justificativa.isEmpty ? 'Não informada' : item.justificativa,
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: processando ? null : onRejeitar,
                icon: const Icon(LucideIcons.x, size: 17),
                label: const Text('Rejeitar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: processando ? null : onAprovar,
                icon: processando
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.check, size: 17),
                label: const Text('Aprovar'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Linha extends StatelessWidget {
  const _Linha(this.rotulo, this.valor, {this.destaque = false});
  final String rotulo;
  final String valor;
  final bool destaque;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(rotulo, style: Theme.of(context).textTheme.bodyMedium)),
        Text(
          valor,
          textAlign: TextAlign.right,
          style: TextStyle(fontWeight: destaque ? FontWeight.w800 : FontWeight.w600, color: destaque ? AppColors.primary : null),
        ),
      ],
    ),
  );
}
