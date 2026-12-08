import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/pdf_actions.dart';
import '../../data/citizen/citizen_data.dart';
import '../../data/company/operation_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_states.dart';
import '../../shared/widgets/delivery_qr_sheet.dart';
import '../../shared/widgets/reason_action_sheet.dart';
import '../catalog/guia_classificacao_sheet.dart';
import '../operations/operations_widgets.dart';
import 'company_controller.dart';
import 'widgets/company_states.dart';
import 'widgets/weight_confirmation_sheet.dart';

class OperacaoDetalhesScreen extends ConsumerWidget {
  const OperacaoDetalhesScreen({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(operacaoDetalhesProvider(id));
    final shortId = id.length > 8 ? id.substring(0, 8) : id;
    return AppBackScope(
      fallbackRoute: '/empresa/operacoes',
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(fallbackRoute: '/empresa/operacoes'),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Operação #$shortId',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text('Gestão operacional', style: AppTextStyles.monoId),
            ],
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => CompanyError(
          error: error,
          onRetry: () => ref.invalidate(operacaoDetalhesProvider(id)),
        ),
        data: (dados) => RefreshIndicator(
          onRefresh: () => ref.refresh(operacaoDetalhesProvider(id).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _Cabecalho(dados),
              const SizedBox(height: 12),
              _Acoes(dados: dados, apenasExcecoes: false),
              const SizedBox(height: 12),
              _PesoCard(dados),
              const SizedBox(height: 12),
              _Secao(
                titulo: 'Produtos recebidos',
                child: Column(
                  children: dados.itens.map(_ProdutoTile.new).toList(),
                ),
              ),
              if (dados.fotos.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Fotos(dados.fotos),
              ],
              const SizedBox(height: 12),
              _Logistica(dados),
              if (dados.avaliacao != null) ...[
                const SizedBox(height: 12),
                _AvaliacaoAtual(dados.avaliacao!),
              ],
              const SizedBox(height: 12),
              _Historico(dados.historico),
              if (dados.podeRegistrarNoShow || dados.podeDesistir) ...[
                const SizedBox(height: 14),
                _Acoes(dados: dados, apenasExcecoes: true),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho(this.dados);
  final OperacaoDetalhesData dados;

  @override
  Widget build(BuildContext context) => AppSectionCard(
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
            size: 24,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dados.cidadao,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              OperationsStatus(dados.estado),
              const SizedBox(height: 6),
              Text(
                'Criada em ${AppFormatters.data(dados.dataCriacao)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PesoCard extends StatelessWidget {
  const _PesoCard(this.dados);
  final OperacaoDetalhesData dados;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Conferência de peso',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _Metrica(
                label: 'Estimado',
                valor:
                    '${AppFormatters.numero(dados.pesoEstimadoKg, casas: 2)} kg',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Metrica(
                label: 'Aferido',
                valor: dados.pesoConfirmadoKg == null
                    ? 'Pendente'
                    : '${AppFormatters.numero(dados.pesoConfirmadoKg, casas: 2)} kg',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Metrica(
                label: 'Diferença',
                valor: dados.diferencaPesoPercentual == null
                    ? 'Pendente'
                    : '${dados.diferencaPesoPercentual! > 0 ? '+' : ''}'
                          '${AppFormatters.numero(dados.diferencaPesoPercentual, casas: 1)}%',
                alerta: dados.diferencaPesoRelevante,
              ),
            ),
          ],
        ),
        if (dados.pesoConfirmadoPor != null) ...[
          const SizedBox(height: 11),
          Text(
            'Aferido por ${dados.pesoConfirmadoPor} em '
            '${AppFormatters.dataHoraTexto(dados.pesoConfirmadoEm ?? '')}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
        if (dados.diferencaPesoRelevante) ...[
          const SizedBox(height: 11),
          const Text(
            'A diferença em relação à estimativa é superior a 20%. Confira o material antes de prosseguir.',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    ),
  );
}

class _Metrica extends StatelessWidget {
  const _Metrica({
    required this.label,
    required this.valor,
    this.alerta = false,
  });
  final String label;
  final String valor;
  final bool alerta;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: alerta
          ? AppColors.error.withValues(alpha: 0.08)
          : AppColors.secondary,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          valor,
          maxLines: 1,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: alerta ? AppColors.error : null,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textLight),
        ),
      ],
    ),
  );
}

class _ProdutoTile extends StatelessWidget {
  const _ProdutoTile(this.item);
  final ItemOperacaoData item;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(item.nome),
    subtitle: Text('${item.quantidade} unidade(s) | ${item.subcategoria}'),
    children: [
      _Dado('Tipo', item.tipo),
      _Dado(
        'Modelo',
        item.modelo?.isNotEmpty == true ? item.modelo! : 'Não informado',
      ),
      _Dado('Ano', item.anoFabricacao?.toString() ?? 'Não informado'),
      _Dado(
        'Peso unitário',
        '${AppFormatters.numero(item.pesoUnitarioKg, casas: 2)} kg',
      ),
      if (item.observacoes?.isNotEmpty == true)
        _Dado('Observações', item.observacoes!),
      if (item.precos != null) ...[
        const Divider(),
        _Dado('Funcionando', AppFormatters.moeda(item.precos!.funcionando)),
        _Dado('Defeito leve', AppFormatters.moeda(item.precos!.defeitoLeve)),
        _Dado('Defeito grave', AppFormatters.moeda(item.precos!.defeitoGrave)),
        _Dado('Sucata', AppFormatters.moeda(item.precos!.sucata)),
      ],
    ],
  );
}

class _Fotos extends ConsumerWidget {
  const _Fotos(this.fotos);
  final List<FotoSolicitacaoData> fotos;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Secao(
    titulo: 'Fotos do produto',
    child: SizedBox(
      height: 155,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: fotos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => FutureBuilder<Uint8List>(
          future: ref
              .read(operationRepositoryProvider)
              .baixarFoto(fotos[index].url),
          builder: (context, snapshot) => Container(
            width: 190,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.backgroundAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: snapshot.hasData
                ? InkWell(
                    onTap: () => _abrirLightbox(context, snapshot.data!),
                    child: Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const _FotoIndisponivel(),
                    ),
                  )
                : snapshot.hasError ||
                      snapshot.connectionState == ConnectionState.done
                ? const _FotoIndisponivel()
                : const Center(child: CircularProgressIndicator()),
          ),
        ),
      ),
    ),
  );

  void _abrirLightbox(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton.filled(
                  tooltip: 'Fechar',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FotoIndisponivel extends StatelessWidget {
  const _FotoIndisponivel();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 28,
            color: AppColors.textLight,
          ),
          SizedBox(height: 6),
          Text(
            'Foto indisponível',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textLight),
          ),
        ],
      ),
    ),
  );
}

class _Logistica extends StatelessWidget {
  const _Logistica(this.dados);
  final OperacaoDetalhesData dados;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Coleta e atribuição',
    child: Column(
      children: [
        _Dado('Empresa', dados.empresa ?? 'Não definida'),
        _Dado('Base', dados.base?['nome'] as String? ?? 'Não definida'),
        _Dado('Ponto', dados.pontoColeta ?? 'Coleta domiciliar'),
        _Dado('Endereço', dados.enderecoColeta ?? 'Não informado'),
        _Dado('Contato', dados.nomeContato ?? 'Não informado'),
        _Dado(
          'Agendamento',
          AppFormatters.dataHoraTexto(dados.dataAgendamento ?? 'Não definido'),
        ),
        _Dado(
          'Atribuída em',
          AppFormatters.dataHoraTexto(dados.atribuidaEm ?? 'Não informado'),
        ),
        _Dado('Tratamento', dados.metodoTratamento ?? 'Ainda não definido'),
      ],
    ),
  );
}

class _AvaliacaoAtual extends StatelessWidget {
  const _AvaliacaoAtual(this.avaliacao);
  final Map<String, dynamic> avaliacao;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Avaliação registrada',
    child: Column(
      children: [
        _Dado('Estado do produto', _rotulo(avaliacao['estado_produto'])),
        _Dado(
          'Valor avaliado',
          AppFormatters.moeda(avaliacao['valor_proposto']),
        ),
        _Dado('Override', _rotulo(avaliacao['status_override'])),
        if ((avaliacao['justificativa_valor'] as String?)?.isNotEmpty == true)
          _Dado('Justificativa', avaliacao['justificativa_valor'] as String),
      ],
    ),
  );

  static String _rotulo(dynamic valor) =>
      (valor?.toString() ?? 'Não informado').replaceAll('_', ' ');
}

class _Historico extends StatelessWidget {
  const _Historico(this.itens);
  final List<HistoricoSolicitacaoData> itens;

  @override
  Widget build(BuildContext context) => _Secao(
    titulo: 'Histórico operacional',
    child: itens.isEmpty
        ? const Text('Nenhum evento operacional registrado.')
        : Column(
            children: itens
                .map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(item.mensagem),
                    subtitle: Text(AppFormatters.dataHoraTexto(item.timestamp)),
                  ),
                )
                .toList(),
          ),
  );
}

class _Acoes extends ConsumerStatefulWidget {
  const _Acoes({required this.dados, this.apenasExcecoes = false});
  final OperacaoDetalhesData dados;
  final bool apenasExcecoes;

  @override
  ConsumerState<_Acoes> createState() => _AcoesState();
}

class _AcoesState extends ConsumerState<_Acoes> {
  bool _processando = false;

  @override
  Widget build(BuildContext context) {
    if (widget.apenasExcecoes) {
      return AppSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'OCORRÊNCIAS E EXCEÇÕES',
              style: AppTextStyles.sectionEyebrow,
            ),
            const SizedBox(height: 4),
            const Text(
              'Imprevistos na coleta',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            if (widget.dados.podeRegistrarNoShow) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _processando ? null : _registrarNoShow,
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text('Registrar ausência (no-show)'),
              ),
            ],
            if (widget.dados.podeDesistir) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.errorText,
                  side: const BorderSide(color: AppColors.error),
                ),
                onPressed: _processando ? null : _desistir,
                icon: const Icon(Icons.exit_to_app_rounded),
                label: const Text('Desistir da coleta'),
              ),
            ],
          ],
        ),
      );
    }

    final temAcaoPrincipal =
        widget.dados.podeConfirmarEntregaQr ||
        widget.dados.podeAvancar ||
        widget.dados.mtrDisponivel;
    final mostrarAgenda =
        widget.dados.estado == 'Solicitado' ||
        widget.dados.estado == 'Buscando Empresa';

    return AppSectionCard(
      key: const Key('operacao_card_acoes_principais'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AÇÕES DA OPERAÇÃO',
                      style: AppTextStyles.sectionEyebrow,
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Próximos passos',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.dados.exigeAvaliacao)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Pronta p/ avaliar',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldText,
                    ),
                  ),
                ),
            ],
          ),
          if (widget.dados.emDisputaPeso ||
              widget.dados.aguardandoAprovacaoPeso) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                widget.dados.emDisputaPeso
                    ? 'Operação pausada por disputa de peso. Aguarde a decisão administrativa antes de finalizar.'
                    : 'Divergência de peso >= 20% registrada. Aguardando aprovação ou contestação pelo cidadão antes de finalizar.',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warningText,
                ),
              ),
            ),
          ],
          if (widget.dados.podeConfirmarEntregaQr) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _processando ? null : _confirmarEntregaQr,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Confirmar entrega (QR + Foto)'),
            ),
          ],
          if (widget.dados.podeAvancar) ...[
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _processando ||
                      (widget.dados.exigeAvaliacao &&
                          (widget.dados.emDisputaPeso ||
                              widget.dados.aguardandoAprovacaoPeso))
                  ? null
                  : _avancar,
              icon: Icon(
                widget.dados.exigeAvaliacao
                    ? LucideIcons.circleCheckBig
                    : Icons.arrow_forward,
                size: 18,
              ),
              label: Text(_rotuloAvanco(widget.dados)),
            ),
          ],
          if (widget.dados.mtrDisponivel) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.dados.mtrPronto ||
                        (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                    ? AppColors.successSoft
                    : AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                        ? 'MTR emitido · SINIR: ${widget.dados.mtrProtocoloSinir}'
                        : widget.dados.mtrPronto
                        ? 'MTR pronto para emissão formal'
                        : 'MTR em modo rascunho — complete o cadastro operacional',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: widget.dados.mtrPronto ||
                              (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                          ? AppColors.successText
                          : AppColors.warningText,
                    ),
                  ),
                  if (!widget.dados.mtrPronto &&
                      (widget.dados.mtrProtocoloSinir ?? '').isEmpty) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          context.push('/empresa/cadastro-operacional'),
                      icon: const Icon(Icons.edit_note_outlined, size: 18),
                      label: const Text('Completar cadastro operacional'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('btn_baixar_mtr'),
              onPressed: _processando ? null : _abrirOpcoesMtr,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(
                widget.dados.mtrPronto ||
                        (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                    ? 'Visualizar, baixar ou compartilhar MTR'
                    : 'Visualizar ou baixar MTR (rascunho)',
              ),
            ),
            if (widget.dados.podeRegistrarSinir) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('btn_registrar_sinir'),
                onPressed: _processando ? null : _registrarSinir,
                icon: const Icon(Icons.fact_check_outlined),
                label: Text(
                  (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                      ? 'Atualizar protocolo SINIR'
                      : 'Registrar protocolo SINIR',
                ),
              ),
            ],
          ],
          if (widget.dados.estado == 'Reciclado' ||
              widget.dados.estado == 'Reutilizado' ||
              widget.dados.estado == 'Descartado') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('empresa_btn_cdf'),
              onPressed: _processando ? null : _abrirOpcoesCdf,
              icon: const Icon(LucideIcons.award, size: 18),
              label: const Text('Emitir Certificado de Destinação (CDF)'),
            ),
          ],
          SizedBox(height: temAcaoPrincipal ? 12 : 10),
          Row(
            children: [
              if (mostrarAgenda) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        context.push('/solicitacoes/${widget.dados.id}/agenda'),
                    icon: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text('Agenda'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: temAcaoPrincipal
                    ? OutlinedButton.icon(
                        onPressed: () =>
                            context.push('/conversas/${widget.dados.id}'),
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Conversa'),
                      )
                    : ElevatedButton.icon(
                        onPressed: () =>
                            context.push('/conversas/${widget.dados.id}'),
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Conversa'),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _avancar() async {
    _AvaliacaoPayload? payload;
    AuditedWeightResult? pesoAuditado;
    if (widget.dados.exigeAvaliacao) {
      payload = await showModalBottomSheet<_AvaliacaoPayload>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.background,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => _AvaliacaoSheet(dados: widget.dados),
      );
    } else if (widget.dados.exigePeso) {
      pesoAuditado = await showAuditedWeightSheet(
        context,
        title: 'Confirmar recebimento',
        description:
            'Informe o peso aferido na balança. Divergências >= 20% exigem justificativa e foto.',
        initialWeight: widget.dados.pesoEstimadoKg,
        estimatedWeight: widget.dados.pesoEstimadoKg,
      );
      if (pesoAuditado != null) {
        payload = _AvaliacaoPayload(peso: pesoAuditado.pesoKg);
      }
    } else {
      payload = const _AvaliacaoPayload();
    }
    if (payload == null || !mounted) return;
    setState(() => _processando = true);
    try {
      final repo = ref.read(operationRepositoryProvider);
      if (pesoAuditado != null) {
        await repo.aferirPeso(
          widget.dados.id,
          pesoAuditado.pesoKg,
          justificativa: pesoAuditado.justificativa,
          foto: pesoAuditado.foto,
        );
      }
      await repo.avancar(
        widget.dados.id,
        pesoKg: pesoAuditado == null ? payload.peso : null,
        metodo: payload.metodo,
        estadoProduto: payload.estadoProduto,
        valorProposto: payload.valor,
        justificativa: payload.justificativa,
      );
      ref.invalidate(operacaoDetalhesProvider(widget.dados.id));
      ref.invalidate(operacoesEmpresaProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Operação atualizada com sucesso.')),
        );
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _abrirOpcoesMtr() async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.dados.mtrPronto ||
                        (widget.dados.mtrProtocoloSinir ?? '').isNotEmpty
                    ? 'Documento MTR (PDF)'
                    : 'Documento MTR — Rascunho (PDF)',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Escolha se deseja abrir o documento para conferência, baixar ou compartilhar.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(
                  Icons.visibility_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Visualizar PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Abre o MTR para conferência imediata'),
                onTap: () => Navigator.pop(sheetCtx, 'visualizar'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.download_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Baixar PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Salva o arquivo MTR no dispositivo'),
                onTap: () => Navigator.pop(sheetCtx, 'baixar'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.share_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Compartilhar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Envia por WhatsApp, e-mail ou outros apps'),
                onTap: () => Navigator.pop(sheetCtx, 'compartilhar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (acao == null || !mounted) return;
    setState(() => _processando = true);
    try {
      final bytes = await ref
          .read(operationRepositoryProvider)
          .baixarMtr(widget.dados.id);
      if (!mounted) return;
      final nomeArquivo = 'MTR-${widget.dados.id.substring(0, 8)}.pdf';
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      switch (acao) {
        case 'visualizar':
          await visualizarPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
        case 'baixar':
          await baixarPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Download iniciado: $nomeArquivo')),
            );
          }
        default:
          await compartilharPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _abrirOpcoesCdf() async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Certificado de Destinação Final (CDF)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Documento formal de comprovação ambiental da destinação desta operação.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(
                  Icons.visibility_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Visualizar PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(sheetCtx, 'visualizar'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.download_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Baixar PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(sheetCtx, 'baixar'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.share_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Compartilhar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(sheetCtx, 'compartilhar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (acao == null || !mounted) return;
    setState(() => _processando = true);
    try {
      final bytes = await ref
          .read(operationRepositoryProvider)
          .baixarCdf(widget.dados.id);
      if (!mounted) return;
      final shortId = widget.dados.id.length > 8
          ? widget.dados.id.substring(0, 8).toUpperCase()
          : widget.dados.id.toUpperCase();
      final nomeArquivo = 'CDF-$shortId.pdf';
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      switch (acao) {
        case 'visualizar':
          await visualizarPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
        case 'baixar':
          await baixarPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Download iniciado: $nomeArquivo')),
            );
          }
        default:
          await compartilharPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _registrarSinir() async {
    final protocolo = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SinirProtocoloSheet(
        valorInicial: widget.dados.mtrProtocoloSinir ?? '',
      ),
    );
    if (protocolo == null || protocolo.trim().isEmpty || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(operationRepositoryProvider)
          .registrarProtocoloSinir(widget.dados.id, protocolo.trim());
      ref.invalidate(operacaoDetalhesProvider(widget.dados.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Protocolo SINIR registrado com sucesso.')),
        );
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _confirmarEntregaQr() async {
    final res = await showCompanyDeliveryConfirmSheet(
      context,
      estimatedWeight: widget.dados.pesoEstimadoKg,
      onSubmit: (dadosEntrega) async {
        try {
          await ref
              .read(operationRepositoryProvider)
              .confirmarEntregaAntifraude(
                widget.dados.id,
                codigo: dadosEntrega.codigo,
                foto: dadosEntrega.foto,
                pesoKg: dadosEntrega.pesoKg,
                justificativa: dadosEntrega.justificativa,
              );
          return null;
        } catch (error) {
          return error is ApiException
              ? error.mensagem
              : 'Não foi possível validar a entrega. Confira os dados e tente novamente.';
        }
      },
    );
    if (res == null || !mounted) return;
    ref.invalidate(operacaoDetalhesProvider(widget.dados.id));
    ref.invalidate(operacoesEmpresaProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Entrega confirmada bilateralmente com QR Code e foto!',
        ),
      ),
    );
  }

  Future<void> _registrarNoShow() async {
    final motivo = await showReasonActionSheet(
      context,
      title: 'Registrar ausência (no-show)',
      description:
          'Informe o motivo da tentativa frustrada. A agenda será reaberta para reagendamento.',
      confirmLabel: 'Registrar ausência',
      hint: 'Ex.: Nenhum responsável atendeu no endereço na janela agendada.',
    );
    if (motivo == null || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(operationRepositoryProvider)
          .registrarNoShow(widget.dados.id, motivo);
      ref.invalidate(operacaoDetalhesProvider(widget.dados.id));
      ref.invalidate(operacoesEmpresaProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ausência registrada. O agendamento foi reaberto para novo horário.',
            ),
          ),
        );
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _desistir() async {
    final motivo = await showReasonActionSheet(
      context,
      title: 'Desistir da coleta',
      description:
          'Informe o motivo obrigatório. A coleta domiciliar será redespachada automaticamente para outra empresa.',
      confirmLabel: 'Confirmar desistência',
      hint: 'Ex.: Veículo indisponível, rota excedida...',
      destructive: true,
    );
    if (motivo == null || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(operationRepositoryProvider)
          .desistir(widget.dados.id, motivo);
      ref.invalidate(operacoesEmpresaProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Desistência registrada. Capacidade liberada e redespacho acionado.',
            ),
          ),
        );
        context.go('/empresa/operacoes');
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  void _erro(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is ApiException
              ? error.mensagem
              : 'Não foi possível concluir a operação.',
        ),
        backgroundColor: AppColors.error,
      ),
    );
  }

  static String _rotuloAvanco(OperacaoDetalhesData dados) {
    if (dados.exigePeso) return 'Confirmar recebimento e peso';
    if (dados.exigeAvaliacao) return 'Avaliar e finalizar';
    return 'Avançar operação';
  }
}

class _AvaliacaoPayload {
  const _AvaliacaoPayload({
    this.peso,
    this.metodo,
    this.estadoProduto,
    this.valor,
    this.justificativa = '',
  });
  final double? peso;
  final String? metodo;
  final String? estadoProduto;
  final double? valor;
  final String justificativa;
}

class _AvaliacaoSheet extends StatefulWidget {
  const _AvaliacaoSheet({required this.dados});
  final OperacaoDetalhesData dados;

  @override
  State<_AvaliacaoSheet> createState() => _AvaliacaoSheetState();
}

class _AvaliacaoSheetState extends State<_AvaliacaoSheet> {
  String _estado = 'funcionando';
  String _metodo = 'reciclagem';
  final _valor = TextEditingController();
  final _justificativa = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _valor.dispose();
    _justificativa.dispose();
    super.dispose();
  }

  String get _rotuloEstado => switch (_estado) {
    'funcionando' => 'Funcionando',
    'defeito_leve' => 'Defeito leve',
    'defeito_grave' => 'Defeito grave',
    _ => 'Sucata',
  };

  String get _rotuloMetodo => switch (_metodo) {
    'reuso' => 'Reuso',
    'descarte_controlado' => 'Descarte controlado',
    _ => 'Reciclagem',
  };

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final pesoRef =
        widget.dados.pesoConfirmadoKg ?? widget.dados.pesoEstimadoKg;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, inset + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Avaliar e finalizar operação',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Defina a condição do material, o tratamento ambiental e confira o resumo antes de encerrar.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ESTADO DO PRODUTO',
                      style: AppTextStyles.sectionEyebrow,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('empresa_btn_guia_classificacao'),
                    onPressed: () => showGuiaClassificacaoSheet(
                      context,
                      permitirSelecao: false,
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(LucideIcons.bookOpen, size: 14),
                    label: const Text(
                      'Guia técnico',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in const [
                    ('funcionando', 'Funcionando'),
                    ('defeito_leve', 'Defeito leve'),
                    ('defeito_grave', 'Defeito grave'),
                    ('sucata', 'Sucata'),
                  ])
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: _estado == item.$1,
                      showCheckmark: false,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.canvas,
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _estado == item.$1
                            ? Colors.white
                            : AppColors.textDark,
                      ),
                      onSelected: (_) => setState(() => _estado = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'TRATAMENTO AMBIENTAL',
                style: AppTextStyles.sectionEyebrow,
              ),
              const SizedBox(height: 8),
              AppPillSegment<String>(
                selected: _metodo,
                onChanged: (value) => setState(() => _metodo = value),
                options: const [
                  AppSegmentOption(value: 'reciclagem', label: 'Reciclagem'),
                  AppSegmentOption(value: 'reuso', label: 'Reuso'),
                  AppSegmentOption(
                    value: 'descarte_controlado',
                    label: 'Controlado',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _valor,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor por item (opcional)',
                  helperText: 'Em branco usa a tabela de preços da EcoTech',
                  prefixText: 'R\$ ',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _justificativa,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Justificativa do valor (se diferente da tabela)',
                  errorText: _erro,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                key: const Key('avaliacao_resumo_finalizacao'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: AppShadows.subtle,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'RESUMO DE FINALIZAÇÃO',
                      style: AppTextStyles.sectionEyebrow,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${widget.dados.cidadao} · ${AppFormatters.numero(pesoRef, casas: 2)} kg',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$_rotuloEstado → $_rotuloMetodo · ${_valor.text.trim().isEmpty ? 'Tabela EcoTech' : 'R\$ ${_valor.text.trim()} / item'}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Ao finalizar, o crédito é lançado ao cidadão e o documento MTR fica disponível.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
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
                    child: ElevatedButton.icon(
                      onPressed: _confirmar,
                      icon: const Icon(LucideIcons.circleCheckBig, size: 17),
                      label: const Text('Finalizar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmar() {
    final textoValor = _valor.text.trim().replaceAll(',', '.');
    final valor = textoValor.isEmpty ? null : double.tryParse(textoValor);
    if (textoValor.isNotEmpty && (valor == null || valor < 0)) {
      setState(() => _erro = 'Informe um valor válido');
      return;
    }
    Navigator.pop(
      context,
      _AvaliacaoPayload(
        metodo: _metodo,
        estadoProduto: _estado,
        valor: valor,
        justificativa: _justificativa.text.trim(),
      ),
    );
  }
}

class _Secao extends StatelessWidget {
  const _Secao({required this.titulo, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _Dado extends StatelessWidget {
  const _Dado(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 115,
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _SinirProtocoloSheet extends StatefulWidget {
  const _SinirProtocoloSheet({this.valorInicial = ''});

  final String valorInicial;

  @override
  State<_SinirProtocoloSheet> createState() => _SinirProtocoloSheetState();
}

class _SinirProtocoloSheetState extends State<_SinirProtocoloSheet> {
  late final TextEditingController _controller;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.valorInicial);
  }

  @override
  void dispose() {
    _controller.dispose();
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
              'Registrar protocolo SINIR',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Informe o número do manifesto protocolado no SINIR para vincular a esta operação.',
              style: TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('sinir_protocolo_input'),
              controller: _controller,
              decoration: InputDecoration(
                labelText: 'Número do protocolo SINIR',
                hintText: 'Ex: SINIR-2026-000123',
                errorText: _erro,
              ),
            ),
            const SizedBox(height: 16),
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
                    key: const Key('sinir_confirmar_btn'),
                    onPressed: () {
                      final val = _controller.text.trim();
                      if (val.length < 4) {
                        setState(
                          () => _erro = 'Informe ao menos 4 caracteres.',
                        );
                        return;
                      }
                      Navigator.pop(context, val);
                    },
                    child: const Text('Salvar SINIR'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
