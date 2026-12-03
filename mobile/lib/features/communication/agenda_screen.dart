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
import '../operations/operations_widgets.dart';
import 'communication_controller.dart';

String rotuloEventoAgenda(String acao) => switch (acao.trim().toUpperCase()) {
  'PROPOSTA' => 'Novo horário proposto',
  'ACEITA' || 'ACEITE' => 'Horário aceito',
  'REJEITADA' || 'RECUSA' => 'Proposta recusada',
  'JANELA_SOLICITADA' => 'Janela solicitada',
  'CRIACAO' => 'Agenda criada',
  _ => acao.replaceAll('_', ' ').toLowerCase(),
};

class AgendaScreen extends ConsumerStatefulWidget {
  const AgendaScreen({required this.solicitacaoId, super.key});

  final String solicitacaoId;

  @override
  ConsumerState<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends ConsumerState<AgendaScreen> {
  bool _processando = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agendaProvider(widget.solicitacaoId));
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Agenda da coleta',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => AppErrorState(
            error: error,
            onRetry: () =>
                ref.invalidate(agendaProvider(widget.solicitacaoId)),
          ),
          data: (agenda) => RefreshIndicator(
            onRefresh: () =>
                ref.refresh(agendaProvider(widget.solicitacaoId).future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 36),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeroJanelaAgenda(agenda),
                        if (agenda.propostaInicio != null &&
                            agenda.inicioConfirmado == null &&
                            _AcoesSecundariasAgenda._permiteAgendamento(
                              agenda.estado,
                            )) ...[
                          const SizedBox(height: 14),
                          _CardPropostaPendente(
                            agenda: agenda,
                            processando: _processando,
                            onAceitar: _aceitar,
                            onRejeitar: _rejeitar,
                          ),
                        ],
                        const SizedBox(height: 14),
                        _AcoesSecundariasAgenda(
                          agenda: agenda,
                          processando: _processando,
                          onPropor: _propor,
                          onChat: () => context.push(
                            '/conversas/${widget.solicitacaoId}',
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Padding(
                          padding: EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(
                            'HISTÓRICO DA AGENDA',
                            style: AppTextStyles.sectionEyebrow,
                          ),
                        ),
                        if (agenda.historico.isEmpty)
                          const AppEmptyState(
                            icon: Icons.history_rounded,
                            message: 'Ainda não há alterações de horário.',
                          )
                        else
                          ...agenda.historico.reversed.map(_EventoAgenda.new),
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

  Future<void> _propor() async {
    final periodo = await showModalBottomSheet<({DateTime inicio, DateTime fim})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _PropostaSheet(),
    );
    if (periodo == null || !mounted) return;
    await _executar(
      () => ref
          .read(communicationRepositoryProvider)
          .proporHorario(widget.solicitacaoId, periodo.inicio, periodo.fim),
      'Proposta enviada.',
    );
  }

  Future<void> _aceitar() => _executar(
    () => ref
        .read(communicationRepositoryProvider)
        .aceitarHorario(widget.solicitacaoId),
    'Horário confirmado.',
  );

  Future<void> _rejeitar() => _executar(
    () => ref
        .read(communicationRepositoryProvider)
        .rejeitarHorario(widget.solicitacaoId),
    'Proposta recusada. Envie uma nova sugestão quando desejar.',
  );

  Future<void> _executar(
    Future<AgendaData> Function() acao,
    String sucesso,
  ) async {
    setState(() => _processando = true);
    try {
      await acao();
      ref.invalidate(agendaProvider(widget.solicitacaoId));
      ref.invalidate(notificacoesProvider);
      ref.invalidate(badgesProvider);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(sucesso)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_mensagemErro(error))));
      }
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  String _mensagemErro(Object error) => error is ApiException
      ? error.mensagem
      : 'Não foi possível atualizar a agenda.';
}

class _HeroJanelaAgenda extends StatelessWidget {
  const _HeroJanelaAgenda(this.agenda);

  final AgendaData agenda;

  @override
  Widget build(BuildContext context) {
    final confirmado = agenda.inicioConfirmado != null;
    final shortId = agenda.solicitacaoId.length > 8
        ? agenda.solicitacaoId.substring(0, 8)
        : agenda.solicitacaoId;
    return Container(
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
            color: Color(0x26195437),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      agenda.cidadao,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Coleta #$shortId',
                      style: AppTextStyles.monoId.copyWith(
                        color: Colors.white.withValues(alpha: .82),
                      ),
                    ),
                  ],
                ),
              ),
              OperationsStatus(agenda.estado),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: .24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      confirmado
                          ? Icons.check_circle_outline_rounded
                          : Icons.calendar_today_outlined,
                      size: 16,
                      color: confirmado ? AppColors.gold : Colors.white,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      confirmado
                          ? 'HORÁRIO CONFIRMADO'
                          : 'JANELA SOLICITADA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: Colors.white.withValues(alpha: .90),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  confirmado
                      ? _formatarPeriodo(
                          agenda.inicioConfirmado,
                          agenda.fimConfirmado,
                        )
                      : _formatarPeriodo(agenda.janelaInicio, agenda.janelaFim),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardPropostaPendente extends StatelessWidget {
  const _CardPropostaPendente({
    required this.agenda,
    required this.processando,
    required this.onAceitar,
    required this.onRejeitar,
  });

  final AgendaData agenda;
  final bool processando;
  final VoidCallback onAceitar;
  final VoidCallback onRejeitar;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    color: AppColors.goldSoft,
    borderColor: AppColors.goldBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.schedule_send_outlined,
              size: 18,
              color: AppColors.goldText,
            ),
            SizedBox(width: 8),
            Text(
              'PROPOSTA DE HORÁRIO PENDENTE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: AppColors.goldText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _formatarPeriodo(agenda.propostaInicio, agenda.propostaFim),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Enviada por ${agenda.propostaAutorNome ?? 'participante'} '
          '(${_rotuloTipoAutor(agenda.propostaAutorTipo)})',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.goldText,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (agenda.podeAceitar || agenda.podeRejeitar) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              if (agenda.podeAceitar)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: processando ? null : onAceitar,
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Aceitar horário'),
                  ),
                ),
              if (agenda.podeAceitar && agenda.podeRejeitar)
                const SizedBox(width: 8),
              if (agenda.podeRejeitar)
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.background,
                      foregroundColor: AppColors.errorText,
                      side: const BorderSide(color: AppColors.errorSoft),
                    ),
                    onPressed: processando ? null : onRejeitar,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Recusar'),
                  ),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _AcoesSecundariasAgenda extends StatelessWidget {
  const _AcoesSecundariasAgenda({
    required this.agenda,
    required this.processando,
    required this.onPropor,
    required this.onChat,
  });

  final AgendaData agenda;
  final bool processando;
  final VoidCallback onPropor;
  final VoidCallback onChat;

  static bool _permiteAgendamento(String estado) {
    final norm = estado.trim().toLowerCase();
    return norm == 'solicitado' || norm == 'buscando empresa';
  }

  @override
  Widget build(BuildContext context) {
    final aberta = _permiteAgendamento(agenda.estado);
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (aberta && agenda.podePropor) ...[
            ElevatedButton.icon(
              onPressed: processando ? null : onPropor,
              icon: const Icon(Icons.edit_calendar_outlined, size: 18),
              label: const Text('Propor novo horário'),
            ),
            const SizedBox(height: 10),
          ] else if (!aberta) ...[
            const Row(
              children: [
                Icon(
                  Icons.event_available_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Coleta já recolhida ou encerrada — não é mais possível alterar o agendamento.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else if (!agenda.podeAceitar && !agenda.podeRejeitar) ...[
          const Row(
            children: [
              Icon(
                Icons.verified_outlined,
                size: 18,
                color: AppColors.primary,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'O horário já está confirmado e não possui ações pendentes.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
          OutlinedButton.icon(
            onPressed: onChat,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: const Text('Abrir conversa desta coleta'),
          ),
        ],
      ),
    );
  }
}

class _EventoAgenda extends StatelessWidget {
  const _EventoAgenda(this.evento);

  final EventoAgendaData evento;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.secondary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.history_rounded,
            size: 19,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rotuloEventoAgenda(evento.acao),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${evento.autorNome} (${_rotuloTipoAutor(evento.autorTipo)}) · '
                '${AppFormatters.dataHoraTexto(evento.criadoEm)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              ),
              if (evento.inicio != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    _formatarPeriodo(evento.inicio, evento.fim),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _PropostaSheet extends StatefulWidget {
  const _PropostaSheet();

  @override
  State<_PropostaSheet> createState() => _PropostaSheetState();
}

class _PropostaSheetState extends State<_PropostaSheet> {
  late DateTime inicio;
  late DateTime fim;

  @override
  void initState() {
    super.initState();
    final amanha = DateTime.now().add(const Duration(days: 1));
    inicio = DateTime(amanha.year, amanha.month, amanha.day, 9);
    fim = inicio.add(const Duration(hours: 2));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Propor novo horário',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Escolha a data e a janela de disponibilidade para esta coleta.',
            style: TextStyle(fontSize: 13, color: AppColors.textLight),
          ),
          const SizedBox(height: 16),
          AppSectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.event_available_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text(
                    'Início',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppFormatters.dataHoraTexto(inicio.toIso8601String()),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _selecionar(true),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.event_busy_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text(
                    'Fim',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    AppFormatters.dataHoraTexto(fim.toIso8601String()),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _selecionar(false),
                ),
              ],
            ),
          ),
          if (!fim.isAfter(inicio)) ...[
            const SizedBox(height: 10),
            const Text(
              'O fim precisa ser posterior ao início.',
              style: TextStyle(
                color: AppColors.errorText,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: fim.isAfter(inicio)
                      ? () => Navigator.pop(context, (inicio: inicio, fim: fim))
                      : null,
                  child: const Text('Enviar proposta'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _selecionar(bool ehInicio) async {
    final base = ehInicio ? inicio : fim;
    final data = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
    );
    if (data == null || !mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (hora == null || !mounted) return;
    final escolhido = DateTime(
      data.year,
      data.month,
      data.day,
      hora.hour,
      hora.minute,
    );
    setState(() {
      if (ehInicio) {
        inicio = escolhido;
        if (!fim.isAfter(inicio)) {
          fim = inicio.add(const Duration(hours: 2));
        }
      } else {
        fim = escolhido;
      }
    });
  }
}

String _rotuloTipoAutor(String? tipo) => switch (tipo) {
  'cidadao' => 'cidadão',
  'empresa' => 'empresa',
  _ => 'sistema',
};

String _formatarPeriodo(String? inicio, String? fim) {
  if (inicio == null || inicio.isEmpty) return 'Não informado';
  final textoInicio = AppFormatters.dataHoraTexto(inicio);
  if (fim == null || fim.isEmpty) return textoInicio;
  final dataInicio = DateTime.tryParse(inicio);
  final dataFim = DateTime.tryParse(fim);
  if (dataInicio != null &&
      dataFim != null &&
      dataInicio.year == dataFim.year &&
      dataInicio.month == dataFim.month &&
      dataInicio.day == dataFim.day) {
    final horaFim =
        '${dataFim.hour.toString().padLeft(2, '0')}:'
        '${dataFim.minute.toString().padLeft(2, '0')}';
    return '$textoInicio até $horaFim';
  }
  return '$textoInicio até ${AppFormatters.dataHoraTexto(fim)}';
}
