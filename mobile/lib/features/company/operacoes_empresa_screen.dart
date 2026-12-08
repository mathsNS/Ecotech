import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters/app_formatters.dart';
import '../../shared/widgets/app_back_button.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_header.dart';
import '../operations/operations_widgets.dart';
import 'company_controller.dart';
import 'widgets/company_navigation.dart';
import 'widgets/company_states.dart';

class OperacoesEmpresaScreen extends ConsumerStatefulWidget {
  const OperacoesEmpresaScreen({super.key});

  @override
  ConsumerState<OperacoesEmpresaScreen> createState() =>
      _OperacoesEmpresaScreenState();
}

class _OperacoesEmpresaScreenState
    extends ConsumerState<OperacoesEmpresaScreen> {
  final _buscaController = TextEditingController();
  Timer? _debounce;
  String _estado = '';
  String _busca = '';
  int _pagina = 1;

  OperacoesConsulta get _consulta =>
      (estado: _estado, busca: _busca, pagina: _pagina);

  @override
  void dispose() {
    _debounce?.cancel();
    _buscaController.dispose();
    super.dispose();
  }

  void _aoBuscar(String valor) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() {
        _busca = valor.trim();
        _pagina = 1;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(operacoesEmpresaProvider(_consulta));
    final usuario = ref.watch(authControllerProvider).valueOrNull;
    final name = usuario?.nome ?? 'EcoTech';
    final isAdmin = usuario?.tipo == 'administrador';
    return AppBackScope(
      child: Scaffold(
        backgroundColor: operationsBackground,
        extendBody: !isAdmin,
        appBar: EcoTechDashboardHeader(
          name: name,
          showBackButton: isAdmin,
        ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.invalidate(operacoesEmpresaProvider(_consulta)),
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () =>
              ref.refresh(operacoesEmpresaProvider(_consulta).future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 27, 16, isAdmin ? 28 : 120),
            children: [
              const Text(
                'Gerenciamento de\nOperações',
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
                'Toque em um card de resumo para filtrar rapidamente por status.',
                style: TextStyle(fontSize: 13.5, color: operationsMuted),
              ),
              const SizedBox(height: 21),
              _Metrics(
                stats: data.estatisticas,
                selectedEstado: _estado,
                onToggleEstado: (estado) => setState(() {
                  _estado = _estado == estado ? '' : estado;
                  _pagina = 1;
                }),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _buscaController,
                onChanged: _aoBuscar,
                decoration: InputDecoration(
                  hintText: 'Buscar por cidadão, ID ou ponto',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _buscaController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpar busca',
                          onPressed: () {
                            _buscaController.clear();
                            setState(() {
                              _busca = '';
                              _pagina = 1;
                            });
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              OperationsFilters(
                selected: _estado,
                onSelected: (value) => setState(() {
                  _estado = value;
                  _pagina = 1;
                }),
              ),
              const SizedBox(height: 24),
              OperationsSectionTitle(total: data.total),
              const SizedBox(height: 14),
              if (data.operacoes.isEmpty)
                const CompanyEmpty(
                  message: 'Nenhuma operação encontrada para este estado.',
                )
              else
                ...data.operacoes.map(
                  (operation) => OperationsCard(
                    title: operation.cidadao,
                    subtitle: operation.pontoColeta ??
                        operation.empresa ??
                        'Destino ainda não definido',
                    status: operation.estado,
                    weight:
                        '${AppFormatters.numero(operation.pesoKg, casas: 1)} kg',
                    date: AppFormatters.data(operation.dataCriacao),
                    shortId: operation.id.substring(
                      0,
                      operation.id.length < 8 ? operation.id.length : 8,
                    ),
                    onDetails: () =>
                        context.push('/empresa/operacoes/${operation.id}'),
                    onSchedule: () => context.push(
                      '/solicitacoes/${operation.id}/agenda',
                    ),
                    onChat: () => context.push('/conversas/${operation.id}'),
                  ),
                ),
              if (data.totalPaginas > 1)
                OperationsPagination(
                  page: data.pagina,
                  totalPages: data.totalPaginas,
                  onPrevious: data.pagina > 1
                      ? () => setState(() => _pagina--)
                      : null,
                  onNext: data.pagina < data.totalPaginas
                      ? () => setState(() => _pagina++)
                      : null,
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: isAdmin
          ? null
          : const CompanyNavigation(selectedIndex: 1),
      ),
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({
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
              key: const Key('operacoes_card_pendentes'),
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
              key: const Key('operacoes_card_em_coleta'),
              icon: Icons.business_outlined,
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
              key: const Key('operacoes_card_processando'),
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
              key: const Key('operacoes_card_finalizadas'),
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
