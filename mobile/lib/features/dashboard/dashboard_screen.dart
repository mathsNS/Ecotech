import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/dashboard/dashboard_data.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/dashboard_widgets.dart';
import '../../shared/widgets/onboarding_help_sheets.dart';
import '../admin/widgets/admin_navigation.dart';
import '../auth/auth_controller.dart';
import '../citizen/widgets/citizen_navigation.dart';
import '../company/widgets/company_navigation.dart';
import '../communication/widgets/communication_actions.dart';
import 'citizen_dashboard_view.dart';
import 'company_dashboard_view.dart';
import 'dashboard_header.dart';
import 'dashboard_controller.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  String? _onboardingVerificadoPara;

  Future<void> _verificarOnboarding(DashboardData dados) async {
    if (dados.tipo != 'cidadao' && dados.tipo != 'empresa') return;
    final chave = '${dados.tipo}:${dados.usuario.id}';
    if (_onboardingVerificadoPara == chave) return;
    _onboardingVerificadoPara = chave;
    final storage = ref.read(onboardingStorageProvider);
    final jaViu = await storage.jaViu(dados.tipo, dados.usuario.id);
    if (jaViu || !mounted) return;
    await storage.marcarVisto(dados.tipo, dados.usuario.id);
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showOnboardingSheet(context, tipo: dados.tipo);
    });
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(dashboardControllerProvider);
    final authUser = ref.watch(authControllerProvider).valueOrNull;
    final dadosAtuais = estado.valueOrNull;
    if (dadosAtuais != null) {
      _verificarOnboarding(dadosAtuais);
    }
    final tipoAtual = dadosAtuais?.tipo ?? authUser?.tipo;
    final nomeAtual = dadosAtuais?.usuario.nome ?? authUser?.nome ?? '';
    final empresa = tipoAtual == 'empresa';
    final citizen = tipoAtual == 'cidadao';
    final noShell = AppShellScope.inShell(context);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      extendBody: true,
      appBar: empresa || citizen
          ? EcoTechDashboardHeader(name: nomeAtual)
          : AppBar(
              title: Image.asset(
                'assets/images/ecotech navbar.png',
                height: 34,
              ),
              actions: [
                const CommunicationActions(),
                IconButton(
                  tooltip: 'Perfil',
                  onPressed: () => context.push('/perfil'),
                  icon: const Icon(Icons.account_circle_outlined),
                ),
              ],
            ),
      body: estado.when(
        loading: () => const AppDashboardSkeleton(),
        error: (erro, _) => _ErroDashboard(
          onRetry: () =>
              ref.read(dashboardControllerProvider.notifier).recarregar(),
        ),
        data: (dados) => switch (dados.tipo) {
          'empresa' => CompanyDashboardView(
            data: dados,
            onRefresh: () =>
                ref.read(dashboardControllerProvider.notifier).recarregar(),
          ),
          'cidadao' => CitizenDashboardView(
            data: dados,
            onRefresh: () =>
                ref.read(dashboardControllerProvider.notifier).recarregar(),
          ),
          _ => RefreshIndicator(
            onRefresh: () =>
                ref.read(dashboardControllerProvider.notifier).recarregar(),
            child: _ConteudoDashboard(dados: dados),
          ),
        },
      ),
      bottomNavigationBar: noShell
          ? null
          : switch (tipoAtual) {
              'cidadao' => const CitizenNavigation(selectedIndex: 0),
              'empresa' => const CompanyNavigation(selectedIndex: 0),
              'administrador' => const AdminNavigation(selectedIndex: 0),
              _ => null,
            },
    );
  }
}

class _ConteudoDashboard extends StatelessWidget {
  const _ConteudoDashboard({required this.dados});

  final DashboardData dados;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final largura = math.min(constraints.maxWidth, 1100.0);
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 112),
          children: [
            Center(
              child: SizedBox(
                width: largura,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Olá, ${dados.usuario.nome.split(' ').first}!',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 30),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Visão geral da operação EcoTech.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 22),
                    _DashboardAdmin(dados),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DashboardAdmin extends StatelessWidget {
  const _DashboardAdmin(this.dados);

  final DashboardData dados;

  @override
  Widget build(BuildContext context) {
    final m = dados.metricas;
    return Column(
      children: [
        DashboardColumns(
          minWidth: 326,
          children: [
            ElevatedButton.icon(
              onPressed: () => context.push('/empresa/operacoes'),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('Operações'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.push('/relatorios'),
              icon: const Icon(Icons.bar_chart_outlined),
              label: const Text('Relatórios'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _MetricGrid(
          cards: [
            MetricCard(
              label: 'Total processado',
              value: '${AppFormatters.numero(m['peso_total_kg'])} kg',
              asset: 'assets/images/credito.png',
            ),
            MetricCard(
              label: 'Solicitações',
              value: '${m['solicitacoes'] ?? 0}',
              asset: 'assets/images/trofeu.png',
            ),
            MetricCard(
              label: 'Impacto evitado',
              value: '${AppFormatters.numero(m['impacto_evitado_kg'])} kg CO₂',
              asset: 'assets/images/planta.png',
            ),
            MetricCard(
              label: 'Receita EcoTech',
              value: AppFormatters.moeda(m['receita']),
              asset: 'assets/images/notif-dinheiro.png',
            ),
          ],
        ),
        const SizedBox(height: 16),
        DashboardSection(
          title: 'Últimas solicitações do sistema',
          subtitle: '${m['ativas'] ?? 0} solicitações ativas',
          child: dados.solicitacoesRecentes.isEmpty
              ? const EmptySection('Nenhuma solicitação cadastrada.')
              : Column(
                  children: dados.solicitacoesRecentes
                      .map(
                        (solicitacao) => _SolicitacaoTile(
                          solicitacao,
                          onTap: () => context.push(
                            '/empresa/operacoes/${solicitacao.id}',
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
      final larguraUtil = constraints.maxWidth / escala;
      final colunas = larguraUtil >= 800
          ? 4
          : larguraUtil >= 340
          ? 2
          : 1;
      final largura = (constraints.maxWidth - (colunas - 1) * 12) / colunas;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: cards
            .map(
              (card) => ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: largura,
                  maxWidth: largura,
                  minHeight: colunas == 1 ? 0 : 132 * escala,
                ),
                child: card,
              ),
            )
            .toList(),
      );
    },
  );
}

class _SolicitacaoTile extends StatelessWidget {
  const _SolicitacaoTile(this.solicitacao, {this.onTap});
  final SolicitacaoResumo solicitacao;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    onTap: onTap,
    leading: CircleAvatar(
      backgroundColor: AppColors.secondary,
      child: Image.asset('assets/images/pacote.png', width: 25),
    ),
    title: Text(
      'Solicitação #${solicitacao.id.substring(0, math.min(8, solicitacao.id.length))}',
    ),
    subtitle: Text(
      '${solicitacao.cidadao} · ${AppFormatters.numero(solicitacao.pesoKg, casas: 2)} kg\n${AppFormatters.data(solicitacao.dataCriacao)}',
    ),
    isThreeLine: true,
    trailing: StatusBadge(solicitacao.estado),
  );
}

class _ErroDashboard extends StatelessWidget {
  const _ErroDashboard({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 44,
            color: AppColors.textLight,
          ),
          const SizedBox(height: 12),
          const Text('Não foi possível carregar o dashboard.'),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: onRetry,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}
