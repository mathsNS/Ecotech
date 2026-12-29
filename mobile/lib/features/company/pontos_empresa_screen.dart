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
import 'widgets/weight_confirmation_sheet.dart';

class PontosEmpresaScreen extends ConsumerWidget {
  const PontosEmpresaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pontosEmpresaProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Pontos de coleta',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.invalidate(pontosEmpresaProvider),
        ),
        data: (pontos) => RefreshIndicator(
          onRefresh: () => ref.refresh(pontosEmpresaProvider.future),
          child: pontos.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                  children: [
                    const _ExplicacaoPontosCard(),
                    const SizedBox(height: 60),
                    CompanyEmpty(
                      message: 'Sua empresa ainda não possui pontos de coleta.',
                      action: ElevatedButton.icon(
                        onPressed: () => _abrirFormulario(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Cadastrar ponto'),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
                  itemCount: pontos.length + 1,
                  itemBuilder: (context, index) => index == 0
                      ? const Padding(
                          padding: EdgeInsets.only(bottom: 14),
                          child: _ExplicacaoPontosCard(),
                        )
                      : _PontoCard(pontos[index - 1]),
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(context, ref),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Novo ponto'),
      ),
      bottomNavigationBar: const CompanyNavigation(selectedIndex: -1),
      ),
    );
  }

  static Future<void> _abrirFormulario(
    BuildContext context,
    WidgetRef ref, [
    PontoEmpresaData? ponto,
  ]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => OperationalForm(
          title: ponto == null ? 'Novo ponto de coleta' : 'Editar ponto',
          initialName: ponto?.nome ?? '',
          currentAddress: ponto?.endereco,
          initialCapacity: ponto?.capacidadeKg ?? 1000,
          initialCategories: ponto?.categoriasAceitas ?? const ['*'],
          initialSchedule: ponto?.horarioFuncionamento ?? const [],
          onSave: (data) => ref
              .read(companyRepositoryProvider)
              .salvarPonto(data, id: ponto?.id),
        ),
      ),
    );
    if (saved == true) ref.invalidate(pontosEmpresaProvider);
  }
}

class _ExplicacaoPontosCard extends StatelessWidget {
  const _ExplicacaoPontosCard();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('pontos_explicacao_card'),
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
            Icon(LucideIcons.mapPin, size: 18, color: AppColors.primaryDark),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pontos de Coleta: recebimento presencial',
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
          'Estes locais ficam visíveis para cidadãos levarem equipamentos até sua empresa. Para configurar veículos e raio de coleta domiciliar, gerencie suas Bases Operacionais.',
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
          onPressed: () => context.push('/empresa/bases'),
          icon: const Icon(LucideIcons.warehouse, size: 15),
          label: const Text('Ir para Bases Operacionais'),
        ),
      ],
    ),
  );
}

class _PontoCard extends ConsumerWidget {
  const _PontoCard(this.ponto);

  final PontoEmpresaData ponto;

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
                Icons.location_on_outlined,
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
                    ponto.nome,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ponto.endereco,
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
            Switch(
              value: ponto.ativa,
              onChanged: (value) => _atividade(context, ref, value),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: ponto.ocupacaoPercentual,
                  minHeight: 8,
                  backgroundColor: AppColors.secondary,
                  valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${AppFormatters.numero(ponto.ocupacaoKg)} / '
              '${AppFormatters.numero(ponto.capacidadeKg)} kg',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () =>
                  PontosEmpresaScreen._abrirFormulario(context, ref, ponto),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Editar'),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '${ponto.solicitacoes.length} entrega${ponto.solicitacoes.length == 1 ? '' : 's'}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
        const Divider(height: 24),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: const Text(
            'Entregas associadas',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          children: ponto.solicitacoes.isEmpty
              ? const [
                  Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Nenhuma entrega associada a este ponto.',
                      style: TextStyle(color: AppColors.textLight),
                    ),
                  ),
                ]
              : ponto.solicitacoes
                    .map(
                      (entrega) =>
                          _EntregaTile(pontoId: ponto.id, entrega: entrega),
                    )
                    .toList(),
        ),
        const SizedBox(height: 8),
        _DestaqueBuscaTile(ponto: ponto),
      ],
    ),
  );

  Future<void> _atividade(
    BuildContext context,
    WidgetRef ref,
    bool ativa,
  ) async {
    try {
      await ref
          .read(companyRepositoryProvider)
          .definirAtividadePonto(ponto.id, ativa);
      if (!context.mounted) return;
      ref.invalidate(pontosEmpresaProvider);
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

class _DestaqueBuscaTile extends ConsumerWidget {
  const _DestaqueBuscaTile({required this.ponto});
  final PontoEmpresaData ponto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTopTier = ponto.planoEmpresa == 'enterprise';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ponto.destaqueAtivo
            ? (isTopTier ? AppColors.goldSoft : AppColors.secondary)
            : AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ponto.destaqueAtivo && isTopTier
              ? AppColors.goldBorder
              : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            ponto.permiteDestaque
                ? (isTopTier ? Icons.star_rounded : Icons.verified_outlined)
                : Icons.lock_outline,
            size: 18,
            color: ponto.destaqueAtivo && isTopTier
                ? AppColors.goldText
                : (ponto.permiteDestaque
                      ? AppColors.primaryDark
                      : AppColors.textLight),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ponto.permiteDestaque
                      ? 'Destaque no mapa e nas buscas'
                      : 'Destaque na primeira pesquisa',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ponto.permiteDestaque
                      ? (isTopTier
                            ? 'Prioridade máxima no topo das recomendações (Enterprise).'
                            : 'Aparece nas recomendações do mapa (Professional).')
                      : 'Disponível nos planos Professional e Enterprise.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textLight,
                  ),
                ),
              ],
            ),
          ),
          if (ponto.permiteDestaque)
            Switch(
              key: Key('destaque_switch_${ponto.id}'),
              value: ponto.destaqueBusca,
              onChanged: (value) => _alternarDestaque(context, ref, value),
            )
          else
            TextButton(
              onPressed: () => context.push('/empresa/planos'),
              child: const Text('Ver planos'),
            ),
        ],
      ),
    );
  }

  Future<void> _alternarDestaque(
    BuildContext context,
    WidgetRef ref,
    bool destaque,
  ) async {
    try {
      await ref
          .read(companyRepositoryProvider)
          .definirDestaquePonto(ponto.id, destaque);
      if (!context.mounted) return;
      ref.invalidate(pontosEmpresaProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.mensagem
                : 'Não foi possível atualizar o destaque.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}

class _EntregaTile extends ConsumerWidget {
  const _EntregaTile({required this.pontoId, required this.entrega});

  final String pontoId;
  final EntregaPontoData entrega;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    contentPadding: EdgeInsets.zero,
    onTap: () => context.push('/empresa/operacoes/${entrega.id}'),
    title: Text(entrega.cidadao),
    subtitle: Text(
      '${AppFormatters.dataHoraTexto(entrega.dataAgendamento ?? '')}\n'
      '${AppFormatters.numero(entrega.pesoKg, casas: 2)} kg · ${entrega.estado}',
    ),
    isThreeLine: true,
    trailing: entrega.podeConfirmar
        ? ElevatedButton(
            onPressed: () => _confirmar(context, ref),
            child: const Text('Receber'),
          )
        : Icon(
            entrega.confirmadoEmpresa
                ? Icons.check_circle_outline
                : Icons.chevron_right,
            color: entrega.confirmadoEmpresa ? AppColors.success : null,
          ),
  );

  Future<void> _confirmar(BuildContext context, WidgetRef ref) async {
    final peso = await showWeightConfirmationSheet(
      context,
      title: 'Confirmar recebimento',
      description: entrega.pesoInformadoCidadao
          ? 'Confira o peso informado pelo cidadão na balança da empresa.'
          : 'O cidadão não informou o peso. Faça a pesagem antes de confirmar.',
      initialWeight: entrega.pesoKg,
    );
    if (peso == null || !context.mounted) return;
    try {
      await ref
          .read(companyRepositoryProvider)
          .confirmarEntrega(pontoId, entrega.id, peso);
      if (!context.mounted) return;
      ref.invalidate(pontosEmpresaProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Recebimento confirmado.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.mensagem
                : 'Não foi possível confirmar o recebimento.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}
