import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/citizen/citizen_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_states.dart';
import '../operations/operations_widgets.dart';
import 'citizen_controller.dart';

class EntregasScreen extends ConsumerStatefulWidget {
  const EntregasScreen({super.key});

  @override
  ConsumerState<EntregasScreen> createState() => _EntregasScreenState();
}

class _EntregasScreenState extends ConsumerState<EntregasScreen> {
  String _filtro = 'todas';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(entregasProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Histórico de incentivos',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => AppErrorState(
            error: error,
            onRetry: () => ref.invalidate(entregasProvider),
          ),
          data: (entregas) {
            final totalValor = entregas.fold<double>(
              0,
              (soma, item) => soma + item.valor,
            );
            final filtradas = entregas.where((item) {
              final status = item.status.toLowerCase();
              return switch (_filtro) {
                'finalizadas' =>
                  status.contains('finaliz') ||
                      status.contains('conclu') ||
                      status.contains('pago'),
                'outras' =>
                  !status.contains('finaliz') &&
                      !status.contains('conclu') &&
                      !status.contains('pago'),
                _ => true,
              };
            }).toList();

            return RefreshIndicator(
              onRefresh: () => ref.refresh(entregasProvider.future),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ResumoIncentivos(
                            totalValor: totalValor,
                            quantidade: entregas.length,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final opcao in const [
                                ('todas', 'Todas'),
                                ('finalizadas', 'Finalizadas'),
                                ('outras', 'Em análise / outras'),
                              ])
                                ChoiceChip(
                                  label: Text(opcao.$2),
                                  selected: _filtro == opcao.$1,
                                  showCheckmark: false,
                                  selectedColor: AppColors.primary,
                                  backgroundColor: AppColors.background,
                                  side: BorderSide(
                                    color: _filtro == opcao.$1
                                        ? AppColors.primaryDark
                                        : AppColors.border,
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _filtro == opcao.$1
                                        ? Colors.white
                                        : AppColors.textLight,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _filtro = opcao.$1),
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          if (filtradas.isEmpty)
                            AppEmptyState(
                              icon: Icons.eco_outlined,
                              title: entregas.isEmpty
                                  ? 'Nenhum incentivo registrado'
                                  : 'Nenhum registro neste filtro',
                              message: entregas.isEmpty
                                  ? 'Conclua um descarte para acumular saldo e EcoPoints.'
                                  : 'Selecione "Todas" para visualizar o histórico completo.',
                            )
                          else
                            ...filtradas.map(_EntregaCard.new),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ResumoIncentivos extends StatelessWidget {
  const _ResumoIncentivos({
    required this.totalValor,
    required this.quantidade,
  });

  final double totalValor;
  final int quantidade;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.gradientStart,
          AppColors.gradientMid,
          AppColors.gradientEnd,
        ],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x24195437),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TOTAL ACUMULADO',
                style: AppTextStyles.sectionEyebrow.copyWith(
                  color: Colors.white.withValues(alpha: .82),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  AppFormatters.moeda(totalValor),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$quantidade ${quantidade == 1 ? 'entrega registrada' : 'entregas registradas'}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .88),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .16),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.emoji_events_outlined,
            color: AppColors.gold,
            size: 28,
          ),
        ),
      ],
    ),
  );
}

class _EntregaCard extends StatelessWidget {
  const _EntregaCard(this.entrega);

  final EntregaData entrega;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 12),
    padding: EdgeInsets.zero,
    child: InkWell(
      onTap: entrega.solicitacaoId == null
          ? null
          : () => context.push('/solicitacoes/${entrega.solicitacaoId}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: AppColors.primaryDark,
                size: 23,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Incentivo por coleta',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entrega.empresa,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textLight,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${AppFormatters.dataTexto(entrega.data)} às ${entrega.hora}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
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
                  AppFormatters.moeda(entrega.valor),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                OperationsStatus(entrega.status),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
