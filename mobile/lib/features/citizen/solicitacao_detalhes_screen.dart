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
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_states.dart';
import '../../shared/widgets/delivery_qr_sheet.dart';
import '../../shared/widgets/reason_action_sheet.dart';
import '../operations/operations_widgets.dart';
import 'citizen_controller.dart';
import 'widgets/company_rating_sheet.dart';

class SolicitacaoDetalhesScreen extends ConsumerWidget {
  const SolicitacaoDetalhesScreen({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(solicitacaoDetalhesProvider(id));
    final shortId = id.length > 8 ? id.substring(0, 8) : id;
    return AppBackScope(
      fallbackRoute: '/solicitacoes',
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(fallbackRoute: '/solicitacoes'),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Detalhes da coleta',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              Text('Solicitação #$shortId', style: AppTextStyles.monoId),
            ],
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => AppErrorState(
            error: error,
            onRetry: () => ref.invalidate(solicitacaoDetalhesProvider(id)),
          ),
          data: (dados) => Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () =>
                      ref.refresh(solicitacaoDetalhesProvider(id).future),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: Column(
                            children: [
                              _CabecalhoStatus(dados),
                              if (dados.estado == 'Reciclado' ||
                                  dados.estado == 'Reutilizado' ||
                                  dados.estado == 'Descartado') ...[
                                const SizedBox(height: 14),
                                _CertificadoDestinacaoCard(dados: dados),
                              ],
                              if (dados.podeAvaliarEmpresa ||
                                  dados.avaliacaoEmpresa != null) ...[
                                const SizedBox(height: 14),
                                _BlocoAvaliacaoEmpresa(dados: dados),
                              ],
                              if (dados.podeGerarQr ||
                                  dados.confirmadoCidadao) ...[
                                const SizedBox(height: 14),
                                _ComprovanteEntregaCard(dados: dados),
                              ],
                              const SizedBox(height: 14),
                              _Pesos(dados),
                              if (dados.podeResponderPeso ||
                                  dados.emDisputaPeso ||
                                  dados.statusPeso == 'aprovado' ||
                                  dados.statusPeso == 'resolvido_admin') ...[
                                const SizedBox(height: 14),
                                _AcordoPesoCard(dados: dados),
                              ],
                              const SizedBox(height: 14),
                              _Secao(
                                eyebrow: 'EQUIPAMENTOS',
                                titulo: 'Produtos informados',
                                child: dados.itens.isEmpty
                                    ? const Text(
                                        'Nenhum produto listado.',
                                        style: TextStyle(
                                          color: AppColors.textLight,
                                        ),
                                      )
                                    : Column(
                                        children: [
                                          for (
                                            var i = 0;
                                            i < dados.itens.length;
                                            i++
                                          ) ...[
                                            if (i > 0)
                                              const Divider(height: 22),
                                            _ProdutoTile(dados.itens[i]),
                                          ],
                                        ],
                                      ),
                              ),
                              if (dados.fotos.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _Secao(
                                  eyebrow: 'REGISTRO VISUAL',
                                  titulo: 'Fotos do produto',
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        height: 150,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: dados.fotos.length,
                                          separatorBuilder: (_, _) =>
                                              const SizedBox(width: 10),
                                          itemBuilder: (context, index) =>
                                              _FotoProtegida(
                                                dados.fotos[index],
                                              ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'Toque em uma foto para ampliar.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              _Secao(
                                eyebrow: 'LOGÍSTICA',
                                titulo: 'Entrega e contato',
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _Dado(
                                      'Forma de entrega',
                                      _tipoColeta(dados.tipoColeta),
                                    ),
                                    _Dado(
                                      'Ponto de coleta',
                                      dados.pontoColeta ?? 'Não se aplica',
                                    ),
                                    _Dado(
                                      'Endereço',
                                      dados.enderecoColeta ??
                                          'Liberado após atribuição',
                                    ),
                                    _Dado(
                                      'Contato',
                                      dados.nomeContato ?? 'Não informado',
                                    ),
                                    _Dado(
                                      'Agendamento',
                                      AppFormatters.dataTexto(
                                        dados.dataAgendamento ?? 'Não definido',
                                      ),
                                    ),
                                    _Dado(
                                      'Tratamento',
                                      dados.metodoTratamento ??
                                          'Ainda não definido',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              _Secao(
                                eyebrow: 'LINHA DO TEMPO',
                                titulo: 'Acompanhamento',
                                child: dados.historico.isEmpty
                                    ? const Text(
                                        'A solicitação foi registrada e aguarda atualização.',
                                        style: TextStyle(
                                          color: AppColors.textLight,
                                        ),
                                      )
                                    : Column(
                                        children: dados.historico
                                            .map(_HistoricoTile.new)
                                            .toList(),
                                      ),
                              ),
                              if (dados.podeCancelar ||
                                  dados.podeRegistrarNoShow) ...[
                                const SizedBox(height: 14),
                                _AcoesExcecaoCidadao(dados: dados),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Row(
                        children: [
                          if (dados.estado == 'Solicitado' ||
                              dados.estado == 'Buscando Empresa') ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    context.push('/solicitacoes/$id/agenda'),
                                icon: const Icon(
                                  Icons.calendar_month_outlined,
                                  size: 18,
                                ),
                                label: const Text('Agenda'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: dados.empresa == null
                                  ? null
                                  : () => context.push('/conversas/$id'),
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 18,
                              ),
                              label: const Text('Conversa'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tipoColeta(String? tipo) => tipo == 'entrega_ponto'
      ? 'Entrega em ponto de coleta'
      : 'Coleta domiciliar';
}

class _CertificadoDestinacaoCard extends ConsumerStatefulWidget {
  const _CertificadoDestinacaoCard({required this.dados});
  final SolicitacaoDetalhesData dados;

  @override
  ConsumerState<_CertificadoDestinacaoCard> createState() =>
      _CertificadoDestinacaoCardState();
}

class _CertificadoDestinacaoCardState
    extends ConsumerState<_CertificadoDestinacaoCard> {
  bool _gerando = false;

  Future<void> _abrirCdf() async {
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
                'Documento oficial comprovando a destinação ambientalmente adequada do seu descarte.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(LucideIcons.eye, color: AppColors.primary),
                title: const Text(
                  'Visualizar PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(sheetCtx, 'visualizar'),
              ),
              ListTile(
                leading: const Icon(
                  LucideIcons.download,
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
                  LucideIcons.share2,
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
    setState(() => _gerando = true);
    try {
      final bytes = await ref
          .read(citizenRepositoryProvider)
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
            AppToast.show(
              context,
              'Download iniciado: $nomeArquivo',
              type: AppToastType.success,
            );
          }
        default:
          await compartilharPdfBytes(bytes, nomeArquivo, shareOrigin: origin);
      }
    } catch (error) {
      if (mounted) {
        AppToast.show(
          context,
          error is ApiException
              ? error.mensagem
              : 'Não foi possível gerar o certificado.',
          type: AppToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                LucideIcons.award,
                size: 20,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'COMPROVAÇÃO AMBIENTAL',
                    style: AppTextStyles.sectionEyebrow,
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Certificado de Destinação (CDF)',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('cidadao_btn_cdf'),
          onPressed: _gerando ? null : _abrirCdf,
          icon: _gerando
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.fileCheck2, size: 17),
          label: const Text('Baixar ou compartilhar Certificado (CDF)'),
        ),
      ],
    ),
  );
}

class _BlocoAvaliacaoEmpresa extends ConsumerStatefulWidget {
  const _BlocoAvaliacaoEmpresa({required this.dados});
  final SolicitacaoDetalhesData dados;

  @override
  ConsumerState<_BlocoAvaliacaoEmpresa> createState() =>
      _BlocoAvaliacaoEmpresaState();
}

class _BlocoAvaliacaoEmpresaState
    extends ConsumerState<_BlocoAvaliacaoEmpresa> {
  bool _enviando = false;

  Future<void> _avaliar() async {
    final resultado = await showCompanyRatingSheet(
      context,
      empresaNome: widget.dados.empresa ?? 'Empresa parceira',
      tipoColeta: widget.dados.tipoColeta,
    );
    if (resultado == null || !mounted) return;
    setState(() => _enviando = true);
    try {
      await ref
          .read(citizenRepositoryProvider)
          .avaliarEmpresa(
            widget.dados.id,
            nota: resultado.nota,
            criterios: resultado.criterios,
            comentario: resultado.comentario,
          );
      ref.invalidate(solicitacaoDetalhesProvider(widget.dados.id));
      if (!mounted) return;
      AppToast.show(
        context,
        'Obrigado pela sua avaliação!',
        type: AppToastType.success,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.mensagem, type: AppToastType.error);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => CompanyRatingCard(
    dados: widget.dados,
    enviando: _enviando,
    onAvaliar: _avaliar,
  );
}

class _ComprovanteEntregaCard extends ConsumerStatefulWidget {
  const _ComprovanteEntregaCard({required this.dados});
  final SolicitacaoDetalhesData dados;

  @override
  ConsumerState<_ComprovanteEntregaCard> createState() =>
      _ComprovanteEntregaCardState();
}

class _ComprovanteEntregaCardState
    extends ConsumerState<_ComprovanteEntregaCard> {
  bool _carregando = false;

  @override
  Widget build(BuildContext context) => _Secao(
    eyebrow: 'COMPROVAÇÃO ANTIFRAUDE',
    titulo: widget.dados.confirmadoCidadao
        ? 'Entrega confirmada bilateralmente'
        : 'QR Code de entrega',
    child: widget.dados.confirmadoCidadao
        ? const Row(
            children: [
              Icon(Icons.verified_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Entrega validada com QR Code e foto do equipamento.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Apresente seu QR Code ou código de contingência ao coletor para validar a entrega.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _carregando ? null : _abrirQr,
                icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                label: Text(
                  _carregando
                      ? 'Carregando QR Code...'
                      : 'Exibir QR Code de entrega',
                ),
              ),
            ],
          ),
  );

  Future<void> _abrirQr() async {
    setState(() => _carregando = true);
    try {
      final comp = await ref
          .read(citizenRepositoryProvider)
          .buscarComprovanteEntrega(widget.dados.id);
      if (mounted) await showCitizenDeliveryQrSheet(context, comp);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiException
                  ? error.mensagem
                  : 'Não foi possível gerar o QR Code de entrega.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }
}

class _AcordoPesoCard extends ConsumerStatefulWidget {
  const _AcordoPesoCard({required this.dados});
  final SolicitacaoDetalhesData dados;

  @override
  ConsumerState<_AcordoPesoCard> createState() => _AcordoPesoCardState();
}

class _AcordoPesoCardState extends ConsumerState<_AcordoPesoCard> {
  bool _processando = false;

  @override
  Widget build(BuildContext context) {
    final dados = widget.dados;
    final emDisputa = dados.emDisputaPeso;
    return _Secao(
      eyebrow: 'CONFERÊNCIA DE PESO',
      titulo: emDisputa
          ? 'Peso em disputa administrativa'
          : dados.podeResponderPeso
          ? 'Confirme o peso aferido'
          : 'Peso consolidado',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            emDisputa
                ? 'Sua contestação foi encaminhada à equipe administrativa. A liquidação ficará pausada até a decisão.'
                : dados.podeResponderPeso
                ? 'A empresa aferiu ${AppFormatters.numero(dados.pesoConfirmadoKg, casas: 2)} kg (estimado: ${AppFormatters.numero(dados.pesoEstimadoKg, casas: 2)} kg). Aprove ou conteste.'
                : 'O peso final foi confirmado em ${AppFormatters.numero(dados.pesoConfirmadoKg, casas: 2)} kg.',
            style: const TextStyle(fontSize: 13, color: AppColors.textLight),
          ),
          if (dados.podeResponderPeso) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _processando ? null : _aprovar,
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Aprovar peso'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.errorText,
                      side: const BorderSide(color: AppColors.error),
                    ),
                    onPressed: _processando ? null : _contestar,
                    icon: const Icon(Icons.report_problem_outlined, size: 18),
                    label: const Text('Contestar'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _aprovar() async {
    setState(() => _processando = true);
    try {
      await ref
          .read(citizenRepositoryProvider)
          .responderPesagem(widget.dados.id, decisao: 'aprovar');
      ref.invalidate(solicitacaoDetalhesProvider(widget.dados.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Peso aprovado com sucesso.')),
        );
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _contestar() async {
    final motivo = await showReasonActionSheet(
      context,
      title: 'Contestar peso aferido',
      description:
          'Descreva a divergência encontrada. A administração revisará o histórico e a foto da pesagem.',
      confirmLabel: 'Abrir disputa',
      hint: 'Ex.: O equipamento pesa aproximadamente 3 kg na balança...',
      destructive: true,
    );
    if (motivo == null || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(citizenRepositoryProvider)
          .responderPesagem(
            widget.dados.id,
            decisao: 'contestar',
            motivo: motivo,
          );
      ref.invalidate(solicitacaoDetalhesProvider(widget.dados.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Disputa de peso aberta e enviada à administração.'),
          ),
        );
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
              : 'Não foi possível enviar sua resposta.',
        ),
        backgroundColor: AppColors.error,
      ),
    );
  }
}

class _AcoesExcecaoCidadao extends ConsumerStatefulWidget {
  const _AcoesExcecaoCidadao({required this.dados});
  final SolicitacaoDetalhesData dados;

  @override
  ConsumerState<_AcoesExcecaoCidadao> createState() =>
      _AcoesExcecaoCidadaoState();
}

class _AcoesExcecaoCidadaoState extends ConsumerState<_AcoesExcecaoCidadao> {
  bool _processando = false;

  @override
  Widget build(BuildContext context) => _Secao(
    eyebrow: 'EXCEÇÕES OPERACIONAIS',
    titulo: 'Precisa cancelar ou relatar ausência?',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.dados.noshowCount > 0) ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Ausência registrada (${widget.dados.noshowCount}x). Você pode propor um novo horário pela Agenda ou cancelar.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.warningText,
              ),
            ),
          ),
        ],
        if (widget.dados.podeRegistrarNoShow) ...[
          OutlinedButton.icon(
            onPressed: _processando ? null : _registrarNoShow,
            icon: const Icon(Icons.event_busy_outlined, size: 18),
            label: const Text('Registrar ausência (no-show)'),
          ),
          const SizedBox(height: 8),
        ],
        if (widget.dados.podeCancelar)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.errorText,
              side: const BorderSide(color: AppColors.error),
            ),
            onPressed: _processando ? null : _cancelar,
            icon: const Icon(Icons.cancel_outlined, size: 18),
            label: const Text('Cancelar solicitação'),
          ),
      ],
    ),
  );

  Future<void> _cancelar() async {
    final motivo = await showReasonActionSheet(
      context,
      title: 'Cancelar solicitação',
      description:
          'O cancelamento libera a agenda e a capacidade reservada. Esta ação não pode ser desfeita.',
      confirmLabel: 'Confirmar cancelamento',
      hint: 'Ex.: Mudança de planos, horário incompatível...',
      requiredReason: false,
      destructive: true,
    );
    if (motivo == null || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(citizenRepositoryProvider)
          .cancelarSolicitacao(widget.dados.id, motivo: motivo);
      ref.invalidate(solicitacaoDetalhesProvider(widget.dados.id));
      ref.invalidate(solicitacoesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Solicitação cancelada com sucesso.')),
        );
      }
    } catch (error) {
      _erro(error);
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _registrarNoShow() async {
    final motivo = await showReasonActionSheet(
      context,
      title: 'Registrar ausência na coleta',
      description:
          'Informe o ocorrido. O agendamento será reaberto para novo horário ou cancelamento.',
      confirmLabel: 'Registrar ausência',
      hint: 'Ex.: Empresa não compareceu na janela combinada...',
    );
    if (motivo == null || !mounted) return;
    setState(() => _processando = true);
    try {
      await ref
          .read(citizenRepositoryProvider)
          .registrarNoShow(widget.dados.id, motivo);
      ref.invalidate(solicitacaoDetalhesProvider(widget.dados.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ausência registrada. Você já pode reagendar ou cancelar.',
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

  void _erro(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is ApiException
              ? error.mensagem
              : 'Não foi possível concluir a ação.',
        ),
        backgroundColor: AppColors.error,
      ),
    );
  }
}

class _CabecalhoStatus extends StatelessWidget {
  const _CabecalhoStatus(this.dados);
  final SolicitacaoDetalhesData dados;

  int get _etapaAtual {
    final s = dados.estado.toLowerCase();
    if (s.contains('recicl') ||
        s.contains('reutiliz') ||
        s.contains('descart') ||
        s.contains('finaliz')) {
      return 4;
    }
    if (s.contains('processamento')) return 3;
    if (s.contains('coletado')) return 2;
    if (dados.empresa != null && dados.empresa!.isNotEmpty) return 1;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final cancelado = dados.estado.toLowerCase().contains('cancel');
    final etapa = _etapaAtual;
    const passos = [
      'Solicitado',
      'Atribuído',
      'Coletado',
      'Triagem',
      'Concluído',
    ];

    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: cancelado ? AppColors.errorSoft : AppColors.secondary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  cancelado
                      ? Icons.cancel_outlined
                      : Icons.local_shipping_outlined,
                  color: cancelado
                      ? AppColors.errorText
                      : AppColors.primaryDark,
                  size: 24,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OperationsStatus(dados.estado),
                    const SizedBox(height: 6),
                    Text(
                      dados.empresa ?? 'Buscando empresa responsável',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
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
          if (!cancelado) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                for (var i = 0; i < passos.length; i++) ...[
                  if (i > 0)
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i <= etapa
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: i <= etapa
                          ? AppColors.primary
                          : AppColors.background,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i <= etapa
                            ? AppColors.primary
                            : AppColors.border,
                        width: 2,
                      ),
                    ),
                    child: i <= etapa
                        ? const Icon(
                            Icons.check,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < passos.length; i++)
                  Flexible(
                    child: Text(
                      passos[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: i == etapa
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: i <= etapa
                            ? AppColors.primaryDark
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Pesos extends StatelessWidget {
  const _Pesos(this.dados);
  final SolicitacaoDetalhesData dados;

  @override
  Widget build(BuildContext context) => _Secao(
    eyebrow: 'PESAGEM',
    titulo: 'Peso do material',
    child: Row(
      children: [
        Expanded(
          child: _PesoItem(
            'Estimado',
            '${AppFormatters.numero(dados.pesoEstimadoKg, casas: 2)} kg',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _PesoItem(
            'Informado por você',
            dados.pesoInformadoCidadao ? 'Sim' : 'Não',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _PesoItem(
            'Aferido pela empresa',
            dados.pesoConfirmadoKg == null
                ? 'Pendente'
                : '${AppFormatters.numero(dados.pesoConfirmadoKg, casas: 2)} kg',
            destaque: dados.pesoConfirmadoKg != null,
          ),
        ),
      ],
    ),
  );
}

class _PesoItem extends StatelessWidget {
  const _PesoItem(this.label, this.value, {this.destaque = false});
  final String label;
  final String value;
  final bool destaque;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: destaque ? AppColors.successSoft : AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
      boxShadow: AppShadows.subtle,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: destaque ? AppColors.primaryDark : AppColors.textDark,
            ),
          ),
        ),
        const SizedBox(height: 4),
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
  final ItemSolicitacaoData item;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              item.nome,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${item.quantidade}x',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          _MiniTag(item.subcategoria.replaceAll('_', ' ')),
          if (item.anoFabricacao != null) _MiniTag('Ano ${item.anoFabricacao}'),
          _MiniTag(
            '${AppFormatters.numero(item.pesoUnitarioKg, casas: 2)} kg/un',
          ),
        ],
      ),
      if (item.observacoes?.isNotEmpty == true) ...[
        const SizedBox(height: 8),
        Text(
          item.observacoes!,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textLight),
        ),
      ],
    ],
  );
}

class _MiniTag extends StatelessWidget {
  const _MiniTag(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(10),
      boxShadow: AppShadows.subtle,
    ),
    child: Text(
      texto,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: AppColors.textLight,
      ),
    ),
  );
}

class _HistoricoTile extends StatelessWidget {
  const _HistoricoTile(this.item);
  final HistoricoSolicitacaoData item;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 5),
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.mensagem,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                AppFormatters.dataHoraTexto(item.timestamp),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _FotoProtegida extends ConsumerWidget {
  const _FotoProtegida(this.foto);
  final FotoSolicitacaoData foto;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FutureBuilder<Uint8List>(
    future: ref.read(citizenRepositoryProvider).baixarFoto(foto.url),
    builder: (context, snapshot) => Container(
      width: 190,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppShadows.subtle,
      ),
      child: snapshot.hasData
          ? InkWell(
              onTap: () => _abrirLightbox(context, snapshot.data!),
              child: Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const _FotoErro(),
              ),
            )
          : snapshot.hasError ||
                snapshot.connectionState == ConnectionState.done
          ? const _FotoErro()
          : const Center(child: CircularProgressIndicator()),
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

class _FotoErro extends StatelessWidget {
  const _FotoErro();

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

class _Secao extends StatelessWidget {
  const _Secao({
    required this.eyebrow,
    required this.titulo,
    required this.child,
  });

  final String eyebrow;
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: AppTextStyles.sectionEyebrow),
        const SizedBox(height: 4),
        Text(
          titulo,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 14),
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
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 122,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.textLight),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
        ),
      ],
    ),
  );
}
