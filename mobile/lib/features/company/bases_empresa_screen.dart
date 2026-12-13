import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/company/company_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_states.dart';
import 'company_controller.dart';
import 'widgets/company_navigation.dart';
import 'widgets/company_states.dart';
import 'widgets/operational_form.dart';

class BasesEmpresaScreen extends ConsumerWidget {
  const BasesEmpresaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(basesEmpresaProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Bases operacionais',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.invalidate(basesEmpresaProvider),
        ),
        data: (bases) => RefreshIndicator(
          onRefresh: () => ref.refresh(basesEmpresaProvider.future),
          child: bases.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                  children: [
                    _ExplicacaoBasesCard(),
                    const SizedBox(height: 60),
                    CompanyEmpty(
                      message:
                          'Cadastre uma base para começar a receber oportunidades de coleta domiciliar.',
                      action: ElevatedButton.icon(
                        onPressed: () => _abrirFormulario(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Cadastrar base'),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
                  itemCount: bases.length + 1,
                  itemBuilder: (context, index) => index == 0
                      ? const Padding(
                          padding: EdgeInsets.only(bottom: 14),
                          child: _ExplicacaoBasesCard(),
                        )
                      : _BaseCard(bases[index - 1]),
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(context, ref),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nova base'),
      ),
      bottomNavigationBar: const CompanyNavigation(selectedIndex: -1),
      ),
    );
  }

  static Future<void> _abrirFormulario(
    BuildContext context,
    WidgetRef ref, [
    BaseEmpresaData? base,
  ]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => OperationalForm(
          title: base == null ? 'Nova base operacional' : 'Editar base',
          initialName: base?.nome ?? '',
          currentAddress: base?.endereco,
          initialCapacity: base?.capacidadeKg ?? 1000,
          initialRadius: base?.raioAtendimentoKm ?? 25,
          initialHomeCollectionRadius:
              base?.raioColetaDomiciliarKm ?? base?.raioAtendimentoKm ?? 25,
          initialHomeCollection: base?.realizaColetaDomiciliar ?? true,
          initialCategories: base?.categoriasAtendidas ?? const ['*'],
          initialSchedule: base?.disponibilidade ?? const [],
          onSave: (data) => ref
              .read(companyRepositoryProvider)
              .salvarBase(data, id: base?.id),
        ),
      ),
    );
    if (saved == true) {
      ref.invalidate(basesEmpresaProvider);
      ref.invalidate(oportunidadesEmpresaProvider);
    }
  }
}

class _ExplicacaoBasesCard extends StatelessWidget {
  const _ExplicacaoBasesCard();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('bases_explicacao_card'),
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: AppColors.secondary,
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.subtle,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(LucideIcons.warehouse, size: 18, color: AppColors.primaryDark),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Base Operacional ≠ Ponto de Coleta',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Bases são seus centros internos de despacho e logística (incluindo coleta domiciliar). Já os Pontos de Coleta são endereços públicos onde o cidadão entrega os eletrônicos presencialmente.',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 30),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => context.push('/empresa/pontos'),
          icon: const Icon(LucideIcons.mapPin, size: 15),
          label: const Text('Ir para Pontos de Coleta'),
        ),
      ],
    ),
  );
}

class _BaseCard extends ConsumerWidget {
  const _BaseCard(this.base);

  final BaseEmpresaData base;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.warehouse_outlined,
                color: AppColors.primaryDark,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    base.nome,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    base.endereco,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: base.ativa ? AppColors.successSoft : AppColors.canvas,
                borderRadius: BorderRadius.circular(16),
                boxShadow: AppShadows.subtle,
              ),
              child: Text(
                base.ativa ? 'Ativa' : 'Inativa',
                style: TextStyle(
                  color: base.ativa
                      ? AppColors.successText
                      : AppColors.textLight,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Metrica(
                label: 'Raio base',
                value: '${AppFormatters.numero(base.raioAtendimentoKm)} km',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Metrica(
                label: 'Disponível',
                value:
                    '${AppFormatters.numero(base.capacidadeDisponivelKg)} kg',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Metrica(
                label: 'Domiciliar',
                value: base.realizaColetaDomiciliar
                    ? '${AppFormatters.numero(base.raioColetaDomiciliarKm ?? base.raioAtendimentoKm)} km'
                    : 'Não',
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    BasesEmpresaScreen._abrirFormulario(context, ref, base),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Editar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: () => _atividade(context, ref),
                child: Text(base.ativa ? 'Desativar' : 'Ativar'),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Future<void> _atividade(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(companyRepositoryProvider)
          .definirAtividadeBase(base.id, !base.ativa);
      if (!context.mounted) return;
      ref.invalidate(basesEmpresaProvider);
      ref.invalidate(oportunidadesEmpresaProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.mensagem
                : 'Não foi possível alterar.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}

class _Metrica extends StatelessWidget {
  const _Metrica({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.backgroundAlt,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textLight, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
