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
import 'widgets/conciliacao_financeira_card.dart';

class DespachoAdminScreen extends ConsumerWidget {
  const DespachoAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(despachoAdminProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: AppBar(
          backgroundColor: AppColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Central de governança e despacho',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          actions: const [CommunicationActions()],
        ),
        bottomNavigationBar: const AdminNavigation(selectedIndex: 2),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => CompanyError(
            error: error,
            onRetry: () => ref.invalidate(despachoAdminProvider),
          ),
          data: (dados) => RefreshIndicator(
            onRefresh: () => ref.refresh(despachoAdminProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 124),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ResumoGovernanca(dados.inconsistencias),
                        if (dados.inconsistencias.conciliacao case final conciliacao?) ...[
                          const SizedBox(height: 14),
                          ConciliacaoFinanceiraCard(conciliacao),
                        ],
                        if (dados.inconsistencias.saquesPendentes.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _SaquesPendentesCard(
                            dados.inconsistencias.saquesPendentes,
                          ),
                        ],
                        if (dados.inconsistencias.disputasPeso.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _DisputasPesoCard(dados.inconsistencias.disputasPeso),
                        ],
                        if (dados
                            .inconsistencias
                            .alertasSubfaturamento
                            .isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _AlertasSubfaturamentoCard(
                            dados.inconsistencias.alertasSubfaturamento,
                          ),
                        ],
                        const SizedBox(height: 14),
                        _MetricasDespacho(dados.metricas),
                        const SizedBox(height: 16),
                        _ResumoStatus(dados.resumo),
                        const SizedBox(height: 12),
                        _Pendentes(dados.pendentes),
                        const SizedBox(height: 12),
                        _Destinatarios(dados.destinatarios),
                        const SizedBox(height: 12),
                        _Atribuicoes(dados.atribuicoes),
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
}

class _ResumoGovernanca extends StatelessWidget {
  const _ResumoGovernanca(this.dados);
  final InconsistenciasAdminData dados;

  @override
  Widget build(BuildContext context) {
    final temPendencias = dados.totalPendencias > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: temPendencias ? AppColors.warningSoft : AppColors.successSoft,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.subtle,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              temPendencias ? LucideIcons.scale : LucideIcons.shieldCheck,
              size: 20,
              color: temPendencias
                  ? AppColors.warningText
                  : AppColors.successText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              temPendencias
                  ? 'Central acionável: ${dados.totalPendencias} pendência(s) aguardando decisão administrativa.'
                  : 'Central operacional em dia: nenhuma pendência crítica aberta.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                height: 1.35,
                color: temPendencias
                    ? AppColors.warningText
                    : AppColors.successText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaquesPendentesCard extends ConsumerWidget {
  const _SaquesPendentesCard(this.itens);
  final List<SaquePendenteAdminData> itens;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Secao(
    titulo: 'Saques Pix pendentes (${itens.length})',
    child: Column(
      children: itens
          .map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.backgroundAlt,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppShadows.subtle,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.usuarioNome} · ${AppFormatters.moeda(item.valor)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Titular: ${item.titular.isEmpty ? '-' : item.titular}'
                    '${item.chavePix.isNotEmpty ? ' · Pix: ${item.chavePix}' : ''}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textLight,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        key: Key('saque_pagar_${item.id}'),
                        onPressed: () => _decidir(context, ref, item, 'pagar'),
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Marcar pago'),
                      ),
                      OutlinedButton.icon(
                        key: Key('saque_estornar_${item.id}'),
                        onPressed: () =>
                            _decidir(context, ref, item, 'estornar'),
                        icon: const Icon(Icons.undo, size: 16),
                        label: const Text('Estornar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
          .toList(),
    ),
  );

  Future<void> _decidir(
    BuildContext context,
    WidgetRef ref,
    SaquePendenteAdminData item,
    String acao,
  ) async {
    final texto = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TextoAcaoSheet(
        titulo: acao == 'pagar'
            ? 'Confirmar pagamento Pix'
            : 'Estornar saque pendente',
        rotulo: acao == 'pagar'
            ? 'Protocolo / comprovante Pix'
            : 'Motivo do estorno',
        botao: acao == 'pagar' ? 'Confirmar pagamento' : 'Confirmar estorno',
      ),
    );
    if (texto == null || texto.isEmpty || !context.mounted) return;
    try {
      await ref
          .read(adminRepositoryProvider)
          .decidirSaque(
            item.id,
            acao: acao,
            protocolo: acao == 'pagar' ? texto : '',
            motivo: acao == 'estornar' ? texto : '',
          );
      if (context.mounted) {
        ref.invalidate(despachoAdminProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              acao == 'pagar'
                  ? 'Saque marcado como pago.'
                  : 'Saque estornado e saldo devolvido.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) _mostrarErro(context, error);
    }
  }
}

class _DisputasPesoCard extends ConsumerWidget {
  const _DisputasPesoCard(this.itens);
  final List<DisputaPesoAdminData> itens;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Secao(
    titulo: 'Disputas de peso (${itens.length})',
    child: Column(
      children: itens
          .map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.backgroundAlt,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppShadows.subtle,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${item.solicitacaoId.substring(0, item.solicitacaoId.length > 8 ? 8 : item.solicitacaoId.length)} · ${item.cidadaoNome}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Estimado: ${AppFormatters.numero(item.pesoEstimadoKg)} kg · '
                    'Aferido: ${item.pesoConfirmadoKg == null ? '-' : '${AppFormatters.numero(item.pesoConfirmadoKg!)} kg'}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  if (item.motivo.isNotEmpty)
                    Text(
                      'Contestação: ${item.motivo}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textLight,
                      ),
                    ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    key: Key('disputa_resolver_${item.solicitacaoId}'),
                    onPressed: () => _resolver(context, ref, item),
                    icon: const Icon(Icons.balance_outlined, size: 16),
                    label: const Text('Resolver disputa'),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    ),
  );

  Future<void> _resolver(
    BuildContext context,
    WidgetRef ref,
    DisputaPesoAdminData item,
  ) async {
    final res = await showModalBottomSheet<({double peso, String justificativa})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DisputaPesoSheet(
        pesoInicial: item.pesoConfirmadoKg ?? item.pesoEstimadoKg,
      ),
    );
    if (res == null || !context.mounted) return;
    try {
      await ref
          .read(adminRepositoryProvider)
          .resolverDisputaPeso(
            item.solicitacaoId,
            pesoFinalKg: res.peso,
            justificativa: res.justificativa,
          );
      if (context.mounted) {
        ref.invalidate(despachoAdminProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Disputa de peso resolvida.')),
        );
      }
    } catch (error) {
      if (context.mounted) _mostrarErro(context, error);
    }
  }
}

class _AlertasSubfaturamentoCard extends ConsumerWidget {
  const _AlertasSubfaturamentoCard(this.itens);
  final List<AlertaSubfaturamentoAdminData> itens;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Secao(
    titulo: 'Alertas de subfaturamento (${itens.length})',
    child: Column(
      children: itens
          .map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.backgroundAlt,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppShadows.subtle,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.empresaNome} · ${item.classe}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Proposto: ${AppFormatters.moeda(item.valorPropostoReais)} · '
                    'Final: ${AppFormatters.moeda(item.valorFinalReais)}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  if (item.motivo.isNotEmpty)
                    Text(
                      item.motivo,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textLight,
                      ),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: Key('subfat_resolver_${item.id}'),
                    onPressed: () async {
                      final nota = await showModalBottomSheet<String>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => const _TextoAcaoSheet(
                          titulo: 'Revisar alerta de subfaturamento',
                          rotulo: 'Nota da revisão administrativa',
                          botao: 'Marcar como revisado',
                        ),
                      );
                      if (nota == null || nota.isEmpty || !context.mounted) {
                        return;
                      }
                      try {
                        await ref
                            .read(adminRepositoryProvider)
                            .resolverSubfaturamento(item.id, nota: nota);
                        if (context.mounted) {
                          ref.invalidate(despachoAdminProvider);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Alerta marcado como revisado.'),
                            ),
                          );
                        }
                      } catch (error) {
                        if (context.mounted) _mostrarErro(context, error);
                      }
                    },
                    icon: const Icon(Icons.done_all, size: 16),
                    label: const Text('Marcar revisado'),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    ),
  );
}

void _mostrarErro(BuildContext context, Object error) {
  if (!context.mounted) return;
  AppToast.show(
    context,
    error is ApiException
        ? error.mensagem
        : 'Não foi possível concluir a ação administrativa.',
    type: AppToastType.error,
  );
}

class _MetricasDespacho extends StatelessWidget {
  const _MetricasDespacho(this.metricas);
  final Map<String, dynamic> metricas;

  @override
  Widget build(BuildContext context) {
    final itens = [
      ('Ofertadas', metricas['solicitacoes_ofertadas'] ?? 0),
      ('Aceitas', metricas['aceitas'] ?? 0),
      ('Taxa de aceite', '${_numero(metricas['taxa_aceite'])}%'),
      ('Taxa de recusa', '${_numero(metricas['taxa_recusa'])}%'),
      ('Min. até oferta', _numero(metricas['minutos_ate_primeira_oferta'])),
      ('Min. até aceite', _numero(metricas['minutos_ate_aceite'])),
      ('Média de rodadas', _numero(metricas['media_rodadas'])),
      ('Sem empresa', metricas['sem_empresa'] ?? 0),
      ('Conflitos', metricas['conflitos'] ?? 0),
      ('Falhas de endereço', metricas['falhas_geocodificacao'] ?? 0),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final largura = (constraints.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: itens
              .map(
                (item) => Container(
                  width: largura,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    boxShadow: AppShadows.card,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.$2}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$1,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textLight,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  static String _numero(dynamic valor) => AppFormatters.numero(valor, casas: 1);
}

class _ResumoStatus extends StatelessWidget {
  const _ResumoStatus(this.itens);
  final List<ResumoOfertaData> itens;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Situação das ofertas',
    child: itens.isEmpty
        ? const Text(
            'Nenhuma oferta registrada.',
            style: TextStyle(color: AppColors.textLight),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final colunas = constraints.maxWidth >= 560 ? 4 : 2;
              final largura =
                  (constraints.maxWidth - (colunas - 1) * 10) / colunas;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: itens.map((item) {
                  final estilo = _estiloOferta(item.status);
                  return Container(
                    width: largura,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: estilo.bg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .72),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            estilo.icon,
                            size: 17,
                            color: estilo.fg,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.total}',
                                style: TextStyle(
                                  fontSize: 19,
                                  height: 1.05,
                                  fontWeight: FontWeight.w800,
                                  color: estilo.fg,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                estilo.rotulo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: estilo.fg.withValues(alpha: .88),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
  );

  static ({Color bg, Color fg, IconData icon, String rotulo}) _estiloOferta(
    String status,
  ) {
    final norm = status.toLowerCase();
    if (norm.contains('aceita')) {
      return (
        bg: AppColors.successSoft,
        fg: AppColors.successText,
        icon: LucideIcons.circleCheck,
        rotulo: 'Aceitas',
      );
    }
    if (norm.contains('aguard')) {
      return (
        bg: AppColors.warningSoft,
        fg: AppColors.warningText,
        icon: LucideIcons.clock,
        rotulo: 'Aguardando',
      );
    }
    if (norm.contains('cancel') || norm.contains('recus')) {
      return (
        bg: AppColors.errorSoft,
        fg: AppColors.errorText,
        icon: LucideIcons.circleX,
        rotulo: norm.contains('recus') ? 'Recusadas' : 'Canceladas',
      );
    }
    return (
      bg: AppColors.canvas,
      fg: AppColors.textLight,
      icon: LucideIcons.timerOff,
      rotulo: _capitalizar(_rotulo(status)),
    );
  }

  static String _capitalizar(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

class _Pendentes extends StatelessWidget {
  const _Pendentes(this.itens);
  final List<DespachoPendenteData> itens;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Buscando empresa',
    child: itens.isEmpty
        ? const Text(
            'Nenhuma solicitação aguardando empresa.',
            style: TextStyle(color: AppColors.textLight),
          )
        : Column(
            children: itens.map((item) {
              final emAndamento = item.esgotadoEm == null;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: emAndamento
                            ? AppColors.warningSoft
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        emAndamento
                            ? LucideIcons.hourglass
                            : LucideIcons.searchX,
                        size: 17,
                        color: emAndamento
                            ? AppColors.warningText
                            : AppColors.textLight,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pedido #${item.id.substring(0, item.id.length < 8 ? item.id.length : 8)}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppFormatters.dataHoraTexto(item.dataCriacao),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: emAndamento
                            ? AppColors.warningSoft
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        emAndamento ? 'Em andamento' : 'Sem empresa',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: emAndamento
                              ? AppColors.warningText
                              : AppColors.textLight,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
  );
}

class _Destinatarios extends StatelessWidget {
  const _Destinatarios(this.itens);
  final List<DestinatarioOfertaData> itens;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Empresas alertadas',
    child: itens.isEmpty
        ? const Text('Nenhuma empresa alertada ainda.')
        : Column(
            children: itens
                .map(
                  (item) => ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text(item.empresaNome),
                    subtitle: Text('${item.baseNome} · rodada ${item.rodada}'),
                    trailing: _Status(item.status),
                    children: [
                      _Dado('Solicitação', '#${item.solicitacaoId.substring(0, 8)}'),
                      _Dado('Alerta enviado', AppFormatters.dataHoraTexto(item.enviadaEm)),
                    ],
                  ),
                )
                .toList(),
          ),
  );
}

class _Atribuicoes extends StatelessWidget {
  const _Atribuicoes(this.itens);
  final List<AtribuicaoData> itens;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Atribuições recentes',
    child: itens.isEmpty
        ? const Text('Nenhuma atribuição registrada.')
        : Column(
            children: itens
                .map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.assignment_turned_in_outlined),
                    title: Text(item.empresaNome),
                    subtitle: Text(
                      '#${item.id.substring(0, 8)} · ${item.totalOfertas} ofertas · ${item.rodadas} rodadas',
                    ),
                    trailing: Text(AppFormatters.dataHoraTexto(item.atribuidaEm)),
                  ),
                )
                .toList(),
          ),
  );
}

class _Secao extends StatelessWidget {
  const _Secao({required this.titulo, required this.child});
  final String titulo;
  final Widget child;
  @override
  Widget build(BuildContext context) => AppSectionCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status(this.status);
  final String status;
  @override
  Widget build(BuildContext context) => Text(
    _rotulo(status),
    style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w700),
  );
}

class _Dado extends StatelessWidget {
  const _Dado(this.rotulo, this.valor);
  final String rotulo;
  final String valor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        Expanded(child: Text(rotulo)),
        Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

String _rotulo(String valor) => valor.replaceAll('_', ' ').toLowerCase();

class _TextoAcaoSheet extends StatefulWidget {
  const _TextoAcaoSheet({
    required this.titulo,
    required this.rotulo,
    required this.botao,
  });

  final String titulo;
  final String rotulo;
  final String botao;

  @override
  State<_TextoAcaoSheet> createState() => _TextoAcaoSheetState();
}

class _TextoAcaoSheetState extends State<_TextoAcaoSheet> {
  final _ctrl = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, inset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.titulo,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('admin_acao_texto_input'),
              controller: _ctrl,
              decoration: InputDecoration(
                labelText: widget.rotulo,
                errorText: _erro,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key('admin_acao_confirmar_btn'),
              onPressed: () {
                final v = _ctrl.text.trim();
                if (v.length < 3) {
                  setState(() => _erro = 'Informe ao menos 3 caracteres.');
                  return;
                }
                Navigator.pop(context, v);
              },
              child: Text(widget.botao),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisputaPesoSheet extends StatefulWidget {
  const _DisputaPesoSheet({required this.pesoInicial});
  final double pesoInicial;

  @override
  State<_DisputaPesoSheet> createState() => _DisputaPesoSheetState();
}

class _DisputaPesoSheetState extends State<_DisputaPesoSheet> {
  late final TextEditingController _pesoCtrl;
  final _justCtrl = TextEditingController();
  String? _erro;

  @override
  void initState() {
    super.initState();
    _pesoCtrl = TextEditingController(
      text: widget.pesoInicial.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _pesoCtrl.dispose();
    _justCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, inset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Resolver disputa de peso',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('disputa_peso_input'),
              controller: _pesoCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Peso final (kg)'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('disputa_just_input'),
              controller: _justCtrl,
              decoration: InputDecoration(
                labelText: 'Justificativa da decisão',
                errorText: _erro,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key('disputa_confirmar_btn'),
              onPressed: () {
                final peso = double.tryParse(
                  _pesoCtrl.text.trim().replaceAll(',', '.'),
                );
                final just = _justCtrl.text.trim();
                if (peso == null || peso <= 0 || just.length < 3) {
                  setState(
                    () => _erro = 'Informe peso válido e justificativa.',
                  );
                  return;
                }
                Navigator.pop(context, (peso: peso, justificativa: just));
              },
              child: const Text('Aplicar peso final'),
            ),
          ],
        ),
      ),
    );
  }
}
