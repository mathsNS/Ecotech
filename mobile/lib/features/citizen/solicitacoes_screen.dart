import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters/app_formatters.dart';
import '../../shared/widgets/app_back_button.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_header.dart';
import '../operations/operations_widgets.dart';
import 'citizen_controller.dart';
import 'widgets/citizen_navigation.dart';
import 'widgets/citizen_states.dart';

class SolicitacoesScreen extends ConsumerStatefulWidget {
  const SolicitacoesScreen({super.key});

  @override
  ConsumerState<SolicitacoesScreen> createState() => _SolicitacoesScreenState();
}

class _SolicitacoesScreenState extends ConsumerState<SolicitacoesScreen> {
  String _estado = '';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(solicitacoesProvider(_estado));
    final name = ref.watch(authControllerProvider).valueOrNull?.nome ?? 'EcoTech';
    return AppBackScope(
      child: Scaffold(
        backgroundColor: operationsBackground,
        appBar: EcoTechDashboardHeader(name: name),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CitizenError(
          error: error,
          onRetry: () => ref.invalidate(solicitacoesProvider(_estado)),
        ),
        data: (page) => RefreshIndicator(
          onRefresh: () => ref.refresh(solicitacoesProvider(_estado).future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 27, 16, 120),
            children: [
              const Text(
                'Minhas\nOperações',
                style: TextStyle(
                  fontSize: 29,
                  height: 1.22,
                  fontWeight: FontWeight.w700,
                  color: operationsDark,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Toque em um card de resumo para filtrar suas solicitações.',
                style: TextStyle(fontSize: 13.5, color: operationsMuted),
              ),
              const SizedBox(height: 21),
              _CitizenMetrics(
                stats: page.estatisticas,
                selectedEstado: _estado,
                onToggleEstado: (estado) => setState(() {
                  _estado = _estado == estado ? '' : estado;
                }),
              ),
              const SizedBox(height: 25),
              OperationsFilters(
                selected: _estado,
                onSelected: (value) => setState(() => _estado = value),
              ),
              const SizedBox(height: 24),
              OperationsSectionTitle(total: page.total),
              const SizedBox(height: 14),
              if (page.itens.isEmpty)
                CitizenEmpty(
                  message: 'Nenhuma solicitação encontrada para este estado.',
                  action: FilledButton(
                    onPressed: () => context.push('/solicitacoes/nova'),
                    child: const Text('Criar solicitação'),
                  ),
                )
              else
                ...page.itens.map(
                  (request) => OperationsCard(
                    title: 'Solicitação #${_shortId(request.id)}',
                    subtitle: request.pontoColeta ??
                        request.empresa ??
                        'Empresa ainda não definida',
                    status: request.estado,
                    weight:
                        '${AppFormatters.numero(request.pesoExibidoKg, casas: 1)} kg',
                    date: AppFormatters.data(request.dataCriacao),
                    shortId: _shortId(request.id),
                    onDetails: () =>
                        context.push('/solicitacoes/${request.id}'),
                    onSchedule: () =>
                        context.push('/solicitacoes/${request.id}/agenda'),
                    onChat: request.empresa == null ||
                            request.empresa!.trim().isEmpty
                        ? null
                        : () => context.push('/conversas/${request.id}'),
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/solicitacoes/nova'),
        backgroundColor: operationsDeepGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nova solicitação'),
      ),
      bottomNavigationBar: const CitizenNavigation(selectedIndex: 1),
      ),
    );
  }

  static String _shortId(String id) =>
      id.substring(0, id.length < 8 ? id.length : 8);
}

class _CitizenMetrics extends StatelessWidget {
  const _CitizenMetrics({
    required this.stats,
    required this.selectedEstado,
    required this.onToggleEstado,
  });

  final Map<String, int> stats;
  final String selectedEstado;
  final ValueChanged<String> onToggleEstado;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: OperationsMetric(
              key: const Key('cidadao_card_pendentes'),
              icon: Icons.alarm_outlined,
              value: stats['pendentes'] ?? 0,
              label: 'Solicitações Pendentes',
              selected: selectedEstado == 'Solicitado',
              onTap: () => onToggleEstado('Solicitado'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OperationsMetric(
              key: const Key('cidadao_card_em_coleta'),
              icon: Icons.local_shipping_outlined,
              value: stats['em_coleta'] ?? 0,
              label: 'Em Coleta',
              selected: selectedEstado == 'Coletado',
              onTap: () => onToggleEstado('Coletado'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: OperationsMetric(
              key: const Key('cidadao_card_processando'),
              icon: Icons.settings_outlined,
              value: stats['processando'] ?? 0,
              label: 'Em Processamento',
              selected: selectedEstado == 'Em Processamento',
              onTap: () => onToggleEstado('Em Processamento'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OperationsMetric(
              key: const Key('cidadao_card_finalizadas'),
              icon: Icons.check_circle_outline,
              value: stats['finalizadas'] ?? 0,
              label: 'Finalizadas',
              selected:
                  selectedEstado == 'finalizadas' ||
                  selectedEstado == 'Reciclado' ||
                  selectedEstado == 'Reutilizado' ||
                  selectedEstado == 'Descartado',
              onTap: () => onToggleEstado('finalizadas'),
            ),
          ),
        ],
      ),
    ],
  );
}
