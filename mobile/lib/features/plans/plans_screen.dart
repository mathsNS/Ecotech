import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/plans/plans_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_states.dart';
import '../company/widgets/company_navigation.dart';
import '../company/widgets/company_states.dart';
import 'plans_controller.dart';

class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  String? _changingPlan;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(plansControllerProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Planos EcoTech',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
      bottomNavigationBar: const CompanyNavigation(selectedIndex: -1),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.read(plansControllerProvider.notifier).reload(),
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () => ref.read(plansControllerProvider.notifier).reload(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
            children: [
              Text(
                'Escolha o plano ideal para sua empresa',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Compare limites e recursos antes de confirmar a alteração.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (data.demoEnvironment) ...[
                const SizedBox(height: 14),
                const _DemoNotice(),
              ],
              const SizedBox(height: 18),
              ...data.plans.map(
                (plan) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _PlanCard(
                    plan: plan,
                    current: plan.id == data.currentPlan,
                    changing: _changingPlan == plan.id,
                    onSelect: () => _confirmChange(data, plan),
                  ),
                ),
              ),
              _EffectiveFeatures(data.featureFlags),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Future<void> _confirmChange(PlansData data, PlanData plan) async {
    if (plan.id == data.currentPlan || _changingPlan != null) return;
    final current = data.plans
        .where((item) => item.id == data.currentPlan)
        .firstOrNull;
    final confirmed = await showModalBottomSheet<bool>(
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
                      color: AppColors.secondary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.workspace_premium_outlined,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Alterar para ${plan.name}?',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                data.gatewayActive && plan.monthlyPrice > 0
                    ? 'Será gerada uma assinatura mensal de '
                          '${AppFormatters.moeda(plan.monthlyPrice)} via Pix '
                          '(Asaas${data.gatewayEnvironment == 'sandbox' ? ' · Sandbox' : ''}). '
                          'O plano é ativado automaticamente após a confirmação.'
                    : 'Seu plano mudará de ${current?.name ?? data.currentPlan} para '
                          '${plan.name}. A alteração é imediata neste ambiente de demonstração.',
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: AppColors.textLight,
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
                      child: Text(
                        data.gatewayActive && plan.monthlyPrice > 0
                            ? 'Gerar cobrança Pix'
                            : 'Confirmar alteração',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _changingPlan = plan.id);
    try {
      if (data.gatewayActive && plan.monthlyPrice > 0) {
        final checkout = await ref
            .read(plansControllerProvider.notifier)
            .startCheckout(plan.id);
        if (!mounted) return;
        await _mostrarCheckoutPix(checkout);
        await ref.read(plansControllerProvider.notifier).reload();
      } else {
        await ref.read(plansControllerProvider.notifier).changePlan(plan.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Plano ${plan.name} ativado com sucesso.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException
          ? error.mensagem
          : 'Não foi possível alterar o plano.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _changingPlan = null);
    }
  }

  Future<void> _mostrarCheckoutPix(PlanCheckoutData checkout) async {
    var copiado = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Assinatura ${checkout.planName}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Valor mensal: ${AppFormatters.moeda(checkout.monthlyPrice)}'
                  '${checkout.environment == 'sandbox' ? ' (Ambiente Sandbox)' : ''}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textLight,
                  ),
                ),
                if ((checkout.pixCopyPaste ?? '').isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: SelectableText(
                      checkout.pixCopyPaste!,
                      maxLines: 3,
                      style: AppTextStyles.monoId.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: checkout.pixCopyPaste!),
                      );
                      setSheetState(() => copiado = true);
                    },
                    icon: Icon(
                      copiado ? Icons.check_circle_outline : Icons.copy,
                      size: 18,
                    ),
                    label: Text(
                      copiado
                          ? 'Código Pix copiado!'
                          : 'Copiar código Pix (Copia e Cola)',
                    ),
                  ),
                ],
                if ((checkout.invoiceUrl ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Link da fatura: ${checkout.invoiceUrl}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Já paguei · Atualizar plano'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.secondary,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, color: AppColors.primary),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Ambiente de demonstração: a troca é imediata e não realiza cobrança.',
          ),
        ),
      ],
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.current,
    required this.changing,
    required this.onSelect,
  });

  final PlanData plan;
  final bool current;
  final bool changing;
  final VoidCallback onSelect;

  IconData get _icon => switch (plan.id) {
    'professional' => Icons.workspace_premium_outlined,
    'enterprise' => Icons.corporate_fare_outlined,
    _ => Icons.eco_outlined,
  };

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '${plan.name}, ${AppFormatters.moeda(plan.monthlyPrice)} por mês',
    child: AppSectionCard(
      color: current ? AppColors.surfaceSubtle : AppColors.background,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: plan.highlighted
                      ? AppColors.goldSoft
                      : AppColors.secondary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _icon,
                  size: 24,
                  color: plan.highlighted
                      ? AppColors.goldText
                      : AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${AppFormatters.moeda(plan.monthlyPrice)}/mês',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (current)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.successSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: AppColors.successText,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Atual',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.successText,
                        ),
                      ),
                    ],
                  ),
                )
              else if (plan.highlighted)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldSoft,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: const Text(
                    'Recomendado',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldText,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            plan.monthlyRequestLimit == null
                ? 'Solicitações mensais ilimitadas'
                : 'Até ${plan.monthlyRequestLimit} solicitações por mês',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...plan.features.map(
            (feature) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(feature)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: current
                ? const OutlinedButton(
                    onPressed: null,
                    child: Text('Plano atual'),
                  )
                : ElevatedButton(
                    onPressed: changing ? null : onSelect,
                    child: changing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Selecionar plano'),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _EffectiveFeatures extends StatelessWidget {
  const _EffectiveFeatures(this.flags);

  final Map<String, bool> flags;

  static const _emBreve = {
    'dashboard_esg',
    'api_integracao',
    'relatorios_automaticos',
    'analytics_regional',
    'suporte_dedicado',
  };

  @override
  Widget build(BuildContext context) {
    final enabled = flags.entries.where((item) => item.value).toList();
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('RECURSOS DO PLANO', style: AppTextStyles.sectionEyebrow),
          const SizedBox(height: 4),
          const Text(
            'Recursos ativos',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          if (enabled.isEmpty)
            const Text(
              'Recursos essenciais do plano Free.',
              style: TextStyle(color: AppColors.textLight),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: enabled.map((item) {
                final emBreve = _emBreve.contains(item.key);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: emBreve ? AppColors.canvas : AppColors.secondary,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        emBreve ? Icons.schedule_outlined : Icons.check,
                        size: 15,
                        color: emBreve
                            ? AppColors.textLight
                            : AppColors.primaryDark,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        emBreve
                            ? '${_flagLabel(item.key)} (Em breve)'
                            : _flagLabel(item.key),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: emBreve
                              ? AppColors.textLight
                              : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  static String _flagLabel(String key) => switch (key) {
    'solicitacoes_ilimitadas' => 'Solicitações ilimitadas',
    'notificacoes_avancadas' => 'Notificações avançadas',
    'historico_completo' => 'Histórico completo',
    'relatorio_pnrs' => 'Relatório PNRS',
    'exportacao_dados' => 'Exportação de dados',
    'mtr' => 'MTR',
    'dashboard_esg' => 'Dashboard ESG',
    'api_integracao' => 'API de integração',
    'multiplos_pontos' => 'Múltiplos pontos',
    'relatorios_automaticos' => 'Relatórios automáticos',
    'analytics_regional' => 'Analytics regional',
    'suporte_dedicado' => 'Suporte dedicado',
    _ => key.replaceAll('_', ' '),
  };
}
