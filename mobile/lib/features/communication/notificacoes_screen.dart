import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/communication/communication_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_states.dart';
import '../auth/auth_controller.dart';
import '../citizen/widgets/citizen_navigation.dart';
import '../company/widgets/company_navigation.dart';
import '../dashboard/dashboard_header.dart';
import 'communication_controller.dart';

class NotificacoesScreen extends ConsumerStatefulWidget {
  const NotificacoesScreen({super.key});

  @override
  ConsumerState<NotificacoesScreen> createState() => _NotificacoesScreenState();
}

class _NotificacoesScreenState extends ConsumerState<NotificacoesScreen> {
  Timer? _timer;
  bool _marcandoTodas = false;
  String _filtro = 'todas';

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => ref.invalidate(notificacoesProvider),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificacoesProvider);
    final usuario = ref.watch(authControllerProvider).valueOrNull;
    final userType = usuario?.tipo;
    final ehAbaCidadao = userType == 'cidadao';
    final filtros = _filtrosParaPerfil(userType);
    if (!filtros.any((item) => item.$1 == _filtro)) {
      _filtro = 'todas';
    }

    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: EcoTechDashboardHeader(
          name: usuario?.nome ?? 'EcoTech',
          showBackButton: !ehAbaCidadao,
        ),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => AppErrorState(
            error: error,
            onRetry: () => ref.invalidate(notificacoesProvider),
          ),
          data: (pagina) {
            final filtradas = pagina.itens
                .where((item) => _correspondeFiltro(item, _filtro))
                .toList();
            final grupos = _agruparPorDia(filtradas);
            return RefreshIndicator(
              onRefresh: () => ref.refresh(notificacoesProvider.future),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Atividades',
                                      style: TextStyle(
                                        fontSize: 27,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.6,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      pagina.naoLidas == 0
                                          ? 'Você está em dia com todas as atualizações.'
                                          : '${pagina.naoLidas} ${pagina.naoLidas == 1 ? 'notificação não lida' : 'notificações não lidas'}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.textLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (pagina.naoLidas > 0)
                                TextButton.icon(
                                  onPressed:
                                      _marcandoTodas ? null : _marcarTodas,
                                  icon: const Icon(
                                    Icons.done_all_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Marcar todas'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 36,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: filtros.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final filtro = filtros[index];
                                final ativo = _filtro == filtro.$1;
                                return ChoiceChip(
                                  label: Text(filtro.$2),
                                  selected: ativo,
                                  showCheckmark: false,
                                  selectedColor: AppColors.primary,
                                  backgroundColor: AppColors.background,
                                  side: BorderSide(
                                    color: ativo
                                        ? AppColors.primaryDark
                                        : AppColors.border,
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: ativo
                                        ? Colors.white
                                        : AppColors.textLight,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _filtro = filtro.$1),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (filtradas.isEmpty)
                            AppEmptyState(
                              icon: Icons.notifications_none_rounded,
                              title: pagina.itens.isEmpty
                                  ? 'Tudo tranquilo por aqui'
                                  : 'Nenhuma notificação neste filtro',
                              message: pagina.itens.isEmpty
                                  ? 'Nenhuma notificação recebida.'
                                  : 'Tente selecionar outra categoria para visualizar mais atualizações.',
                            )
                          else
                            for (final grupo in grupos.entries) ...[
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 10,
                                  top: 4,
                                ),
                                child: Text(
                                  grupo.key,
                                  style: AppTextStyles.sectionEyebrow.copyWith(
                                    color: AppColors.textLight,
                                  ),
                                ),
                              ),
                              ...grupo.value.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _NotificacaoCard(
                                    notificacao: item,
                                    onTap: () => _abrir(item),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        bottomNavigationBar: switch (userType) {
          'cidadao' => const CitizenNavigation(selectedIndex: 3),
          'empresa' => const CompanyNavigation(selectedIndex: -1),
          _ => null,
        },
      ),
    );
  }

  static List<(String, String)> _filtrosParaPerfil(String? tipo) =>
      tipo == 'empresa'
      ? const [
          ('todas', 'Todas'),
          ('nao_lidas', 'Não lidas'),
          ('oportunidade', 'Oportunidades'),
          ('agenda', 'Agenda'),
          ('mensagem', 'Mensagens'),
        ]
      : const [
          ('todas', 'Todas'),
          ('nao_lidas', 'Não lidas'),
          ('coleta', 'Coletas'),
          ('agenda', 'Agenda'),
          ('pagamento', 'Financeiro'),
        ];

  static bool _correspondeFiltro(NotificacaoData item, String filtro) {
    if (filtro == 'todas') return true;
    if (filtro == 'nao_lidas') return !item.lida;
    if (filtro == 'coleta') {
      return item.tipo == 'estado' ||
          item.tipo == 'coleta' ||
          item.tipo == 'entrega';
    }
    return item.tipo == filtro;
  }

  static Map<String, List<NotificacaoData>> _agruparPorDia(
    List<NotificacaoData> itens,
  ) {
    final hoje = DateUtils.dateOnly(DateTime.now());
    final ontem = hoje.subtract(const Duration(days: 1));
    final grupos = <String, List<NotificacaoData>>{};
    for (final item in itens) {
      final data = DateTime.tryParse(item.criadaEm)?.toLocal();
      final chave = data == null
          ? 'ATUALIZAÇÕES'
          : DateUtils.dateOnly(data) == hoje
          ? 'HOJE'
          : DateUtils.dateOnly(data) == ontem
          ? 'ONTEM'
          : AppFormatters.data(data);
      grupos.putIfAbsent(chave, () => []).add(item);
    }
    return grupos;
  }

  Future<void> _marcarTodas() async {
    setState(() => _marcandoTodas = true);
    try {
      await ref.read(communicationRepositoryProvider).marcarNotificacoesLidas();
      ref.invalidate(notificacoesProvider);
      ref.invalidate(badgesProvider);
    } catch (error) {
      _mostrarErro(error);
    } finally {
      if (mounted) setState(() => _marcandoTodas = false);
    }
  }

  Future<void> _abrir(NotificacaoData notificacao) async {
    try {
      if (!notificacao.lida) {
        await ref
            .read(communicationRepositoryProvider)
            .marcarNotificacoesLidas(id: notificacao.id);
        ref.invalidate(notificacoesProvider);
        ref.invalidate(badgesProvider);
      }
      if (!mounted) return;
      final destino = notificacao.destino;
      if (destino != '/notificacoes') context.push(destino);
    } catch (error) {
      _mostrarErro(error);
    }
  }

  void _mostrarErro(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is ApiException
              ? error.mensagem
              : 'Não foi possível atualizar as notificações.',
        ),
      ),
    );
  }
}

class _NotificacaoCard extends StatelessWidget {
  const _NotificacaoCard({required this.notificacao, required this.onTap});

  final NotificacaoData notificacao;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final estilo = _estiloTipo(notificacao.tipo);
    return Material(
      color: notificacao.lida
          ? AppColors.background
          : AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: notificacao.lida
                  ? AppColors.border
                  : AppColors.primary.withValues(alpha: 0.35),
            ),
            boxShadow: const [
              BoxShadow(
                color: AppColors.cardShadow,
                blurRadius: 3,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: estilo.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(estilo.icone, color: estilo.fg, size: 22),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notificacao.titulo,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: notificacao.lida
                                  ? FontWeight.w700
                                  : FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        if (!notificacao.lida)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      notificacao.mensagem,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: AppColors.textLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_outlined,
                          size: 13,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            AppFormatters.dataHoraTexto(notificacao.criadaEm),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static ({IconData icone, Color bg, Color fg}) _estiloTipo(String tipo) =>
      switch (tipo) {
        'oportunidade' => (
          icone: Icons.campaign_outlined,
          bg: AppColors.secondary,
          fg: AppColors.primaryDark,
        ),
        'mensagem' => (
          icone: Icons.chat_bubble_outline_rounded,
          bg: AppColors.secondary,
          fg: AppColors.primary,
        ),
        'agenda' => (
          icone: Icons.calendar_month_outlined,
          bg: AppColors.warningSoft,
          fg: AppColors.warningText,
        ),
        'pagamento' => (
          icone: Icons.payments_outlined,
          bg: AppColors.goldSoft,
          fg: AppColors.goldText,
        ),
        'mtr' => (
          icone: Icons.picture_as_pdf_outlined,
          bg: AppColors.secondary,
          fg: AppColors.primaryDark,
        ),
        'estado' => (
          icone: Icons.sync_rounded,
          bg: AppColors.successSoft,
          fg: AppColors.successText,
        ),
        _ => (
          icone: Icons.local_shipping_outlined,
          bg: AppColors.secondary,
          fg: AppColors.primaryDark,
        ),
      };
}
