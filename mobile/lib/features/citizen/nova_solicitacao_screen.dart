import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/data/br_locations.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/formatters/input_masks.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/schedule_validator.dart';
import '../../data/citizen/citizen_data.dart';
import '../../data/citizen/citizen_repository.dart';
import '../../data/citizen/solicitation_draft_storage.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/legal_sheets.dart';
import '../catalog/guia_classificacao_sheet.dart';
import '../dashboard/dashboard_controller.dart';
import 'citizen_controller.dart';
import 'pontos_screen.dart';
import 'widgets/citizen_states.dart';
import 'widgets/collection_fields.dart';
import 'widgets/collection_progress.dart';
import 'widgets/collection_tips.dart';
import 'widgets/point_delivery_header.dart';

class NovaSolicitacaoScreen extends ConsumerStatefulWidget {
  const NovaSolicitacaoScreen({
    this.tipoInicial,
    this.pontoIdInicial,
    this.categoriaInicial,
    this.subcategoriaInicial,
    this.nomeInicial,
    this.pesoInicial,
    this.exibirPopupLgpd = true,
    super.key,
  });

  final String? tipoInicial;
  final String? pontoIdInicial;
  final String? categoriaInicial;
  final String? subcategoriaInicial;
  final String? nomeInicial;
  final String? pesoInicial;
  final bool exibirPopupLgpd;

  @override
  ConsumerState<NovaSolicitacaoScreen> createState() =>
      _NovaSolicitacaoScreenState();
}

class _NovaSolicitacaoScreenState extends ConsumerState<NovaSolicitacaoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _actionsKey = GlobalKey();
  final _scroll = ScrollController();
  final _nome = TextEditingController();
  final _quantidadeInput = TextEditingController(text: '1');
  final _peso = TextEditingController();
  final _observacoes = TextEditingController();
  final _cep = TextEditingController();
  final _logradouro = TextEditingController();
  final _numero = TextEditingController();
  final _complemento = TextEditingController();
  final _bairro = TextEditingController();
  final _cidade = TextEditingController();
  final _uf = TextEditingController();
  final _referencia = TextEditingController();
  final _contato = TextEditingController();

  int _etapa = 0;
  bool get _entregaPresencial => widget.tipoInicial == 'entrega_ponto';
  String _tipoDispositivo = 'celular';
  String _subcategoria = 'smartphone_basico';
  int _ano = 2020;
  int get _quantidade => int.tryParse(_quantidadeInput.text) ?? 0;
  bool _pesoDesconhecido = true;
  late String _tipoColeta;
  String? _pontoId;
  DateTime? _data;
  TimeOfDay? _inicio;
  TimeOfDay? _fim;
  List<XFile> _fotos = [];
  bool _consultandoCep = false;
  bool _carregandoCidades = false;
  bool _enviando = false;
  bool _inicializacaoConcluida = false;
  String _ultimoCepConsultado = '';
  Timer? _draftDebounce;
  Timer? _cepDebounce;

  static const _subcategorias = <String, List<(String, String)>>{
    'celular': [
      ('smartphone_basico', 'Smartphone Básico'),
      ('smartphone_medio', 'Smartphone Médio'),
      ('smartphone_premium', 'Smartphone Premium'),
      ('iphone', 'iPhone'),
    ],
    'computador': [
      ('notebook_basico', 'Notebook Básico'),
      ('notebook_gamer', 'Notebook Gamer'),
      ('desktop', 'Desktop'),
    ],
    'eletrodomestico': [
      ('geladeira', 'Geladeira'),
      ('lavadora', 'Lavadora'),
      ('ar_condicionado', 'Ar-condicionado'),
      ('micro_ondas', 'Micro-ondas'),
      ('tv', 'TV'),
    ],
  };

  static String _rotuloSubcategoria(String chave) {
    for (final lista in _subcategorias.values) {
      for (final item in lista) {
        if (item.$1 == chave) return item.$2;
      }
    }
    return chave;
  }

  @override
  void initState() {
    super.initState();
    _tipoColeta = widget.tipoInicial == 'entrega_ponto'
        ? 'entrega_ponto'
        : 'domiciliar';
    _pontoId = widget.pontoIdInicial;
    final cat = widget.categoriaInicial;
    if (cat != null && _subcategorias.containsKey(cat)) {
      _tipoDispositivo = cat;
      final sub = widget.subcategoriaInicial;
      final lista = _subcategorias[cat]!;
      _subcategoria =
          (sub != null && lista.any((item) => item.$1 == sub))
          ? sub
          : lista.first.$1;
    }
    if ((widget.nomeInicial ?? '').trim().isNotEmpty) {
      _nome.text = widget.nomeInicial!.trim();
    }
    if ((widget.pesoInicial ?? '').trim().isNotEmpty) {
      final parsed = double.tryParse(widget.pesoInicial!.replaceAll(',', '.'));
      if (parsed != null && parsed > 0) {
        _pesoDesconhecido = false;
        _peso.text = parsed.toStringAsFixed(parsed < 1 ? 2 : 1).replaceAll('.', ',');
      }
    }
    for (final c in _todosControllers) {
      c.addListener(_agendarSalvarRascunho);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _inicializarFluxo());
  }

  List<TextEditingController> get _todosControllers => [
    _nome,
    _quantidadeInput,
    _peso,
    _observacoes,
    _cep,
    _logradouro,
    _numero,
    _complemento,
    _bairro,
    _cidade,
    _uf,
    _referencia,
    _contato,
  ];

  Future<void> _abrirGuiaClassificacao() async {
    final selecao = await showGuiaClassificacaoSheet(
      context,
      categoriaInicial: _tipoDispositivo,
      subcategoriaDestaque: _subcategoria,
      permitirSelecao: true,
    );
    if (selecao == null || !mounted) return;
    setState(() {
      if (_subcategorias.containsKey(selecao.categoria)) {
        _tipoDispositivo = selecao.categoria;
        final lista = _subcategorias[selecao.categoria]!;
        _subcategoria = lista.any((item) => item.$1 == selecao.subcategoria)
            ? selecao.subcategoria
            : lista.first.$1;
      }
      if ((selecao.nome ?? '').trim().isNotEmpty) {
        _nome.text = selecao.nome!.trim();
      }
      if (selecao.pesoMedioKg != null && selecao.pesoMedioKg! > 0) {
        _pesoDesconhecido = false;
        final p = selecao.pesoMedioKg!;
        _peso.text = p.toStringAsFixed(p < 1 ? 2 : 1).replaceAll('.', ',');
      }
    });
    _agendarSalvarRascunho();
  }

  bool get _temDadosPreenchidos =>
      _nome.text.trim().isNotEmpty ||
      _observacoes.text.trim().isNotEmpty ||
      (!_pesoDesconhecido && _peso.text.trim().isNotEmpty) ||
      _cep.text.trim().isNotEmpty ||
      _logradouro.text.trim().isNotEmpty ||
      _contato.text.trim().isNotEmpty ||
      _fotos.isNotEmpty;

  Future<void> _inicializarFluxo() async {
    if (!mounted || _inicializacaoConcluida) return;
    _inicializacaoConcluida = true;
    final storage = ref.read(solicitationDraftStorageProvider);
    final draft = await storage.carregar();
    if (!mounted) return;
    var restaurou = false;
    if (draft != null && draft.temConteudoUtil) {
      final continuar = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => AlertDialog(
          title: const Row(
            children: [
              Icon(LucideIcons.fileClock, color: AppColors.primary, size: 22),
              SizedBox(width: 10),
              Expanded(child: Text('Continuar de onde parou?')),
            ],
          ),
          content: const Text(
            'Encontramos um rascunho salvo da sua última solicitação. Deseja retomar o preenchimento ou iniciar do zero?',
          ),
          actions: [
            TextButton(
              key: const Key('rascunho_descartar_btn'),
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Iniciar do zero'),
            ),
            ElevatedButton(
              key: const Key('rascunho_continuar_btn'),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Continuar rascunho'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (continuar == true) {
        _aplicarRascunho(draft);
        restaurou = true;
      } else {
        await storage.limpar();
      }
    }
    if (!mounted || restaurou || !widget.exibirPopupLgpd) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.shieldAlert, color: AppColors.primary, size: 22),
            SizedBox(width: 10),
            Expanded(child: Text('Proteja seus dados antes do descarte')),
          ],
        ),
        content: const Text(
          avisoLimpezaDadosDispositivo,
          style: TextStyle(height: 1.45),
        ),
        actions: [
          ElevatedButton(
            key: const Key('popup_lgpd_entendi_btn'),
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Entendi, continuar'),
          ),
        ],
      ),
    );
  }

  void _aplicarRascunho(SolicitationDraft draft) {
    setState(() {
      if (!_entregaPresencial) {
        _tipoColeta = draft.tipoColeta;
        _pontoId = draft.pontoId;
      }
      _etapa = draft.etapa.clamp(0, 2);
      if (_subcategorias.containsKey(draft.tipoDispositivo)) {
        _tipoDispositivo = draft.tipoDispositivo;
        final validas = _subcategorias[_tipoDispositivo]!.map((e) => e.$1);
        _subcategoria = validas.contains(draft.subcategoria)
            ? draft.subcategoria
            : _subcategorias[_tipoDispositivo]!.first.$1;
      }
      _ano = draft.ano;
      _pesoDesconhecido = draft.pesoDesconhecido;
      _nome.text = draft.nome;
      _quantidadeInput.text = draft.quantidade.isEmpty ? '1' : draft.quantidade;
      _peso.text = draft.peso;
      _observacoes.text = draft.observacoes;
      _cep.text = draft.cep;
      _ultimoCepConsultado = InputMasks.apenasDigitos(draft.cep);
      _logradouro.text = draft.logradouro;
      _numero.text = draft.numero;
      _complemento.text = draft.complemento;
      _bairro.text = draft.bairro;
      _cidade.text = draft.cidade;
      _uf.text = draft.uf;
      _referencia.text = draft.referencia;
      _contato.text = draft.contato;
      _data = draft.dataIso != null ? DateTime.tryParse(draft.dataIso!) : null;
      _inicio = _parseHora(draft.horarioInicio);
      _fim = _parseHora(draft.horarioFim);
    });
  }

  static TimeOfDay? _parseHora(String? raw) {
    if (raw == null || !raw.contains(':')) return null;
    final parts = raw.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  SolicitationDraft _montarRascunho() {
    String? fmtHora(TimeOfDay? v) => v == null
        ? null
        : '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
    return SolicitationDraft(
      tipoColeta: _tipoColeta,
      pontoId: _pontoId,
      etapa: _etapa,
      tipoDispositivo: _tipoDispositivo,
      subcategoria: _subcategoria,
      nome: _nome.text,
      ano: _ano,
      quantidade: _quantidadeInput.text,
      pesoDesconhecido: _pesoDesconhecido,
      peso: _peso.text,
      observacoes: _observacoes.text,
      cep: _cep.text,
      logradouro: _logradouro.text,
      numero: _numero.text,
      complemento: _complemento.text,
      bairro: _bairro.text,
      cidade: _cidade.text,
      uf: _uf.text,
      referencia: _referencia.text,
      contato: _contato.text,
      dataIso: _data?.toIso8601String(),
      horarioInicio: fmtHora(_inicio),
      horarioFim: fmtHora(_fim),
    );
  }

  void _agendarSalvarRascunho() {
    if (_enviando) return;
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || _enviando) return;
      final draft = _montarRascunho();
      if (draft.temConteudoUtil) {
        ref.read(solicitationDraftStorageProvider).salvar(draft);
      }
    });
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _cepDebounce?.cancel();
    _scroll.dispose();
    for (final controller in _todosControllers) {
      controller.removeListener(_agendarSalvarRascunho);
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _etapa == 0 && !_enviando && !_temDadosPreenchidos,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && !_enviando) _voltar();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Voltar',
          onPressed: _enviando ? null : _voltar,
          icon: const Icon(Icons.arrow_back),
        ),
        backgroundColor: AppColors.surfaceSubtle,
        toolbarHeight: 40 + MediaQuery.textScalerOf(context).scale(36),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tipoColeta == 'domiciliar'
                  ? 'COLETA DOMICILIAR'
                  : 'ENTREGA NO PONTO',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.primary,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _entregaPresencial
                  ? 'Descarte no ponto'
                  : 'Nova solicitação de descarte',
              maxLines: 3,
              softWrap: true,
              overflow: TextOverflow.visible,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 576),
                    child: AbsorbPointer(
                      absorbing: _enviando,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            if (_entregaPresencial)
                              _resumoPonto()
                            else
                              CollectionProgress(
                                step: _etapa,
                                atCollectionPoint:
                                    _tipoColeta == 'entrega_ponto',
                              ),
                            const SizedBox(height: 24),
                            switch (_etapa) {
                              0 => _produto(),
                              1 => _entrega(),
                              _ => _agenda(),
                            },
                            const SizedBox(height: 20),
                            const CollectionTips(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _acoes(),
          ],
        ),
      ),
    ),
  );

  Widget _acoes() => Container(
    key: _actionsKey,
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 576),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 360 &&
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final back = OutlinedButton(
              onPressed: _enviando
                  ? null
                  : (_entregaPresencial && _etapa == 0
                        ? _trocarPonto
                        : _voltar),
              child: Text(
                _etapa == 0
                    ? (_entregaPresencial ? 'Trocar ponto' : 'Cancelar')
                    : 'Anterior',
                textAlign: TextAlign.center,
              ),
            );
            final next = ElevatedButton(
              onPressed: _enviando ? null : (_etapa == 2 ? _enviar : _avancar),
              child: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _etapa == 2
                          ? (_entregaPresencial
                                ? 'Confirmar agendamento no ponto'
                                : 'Criar solicitação')
                          : 'Próximo',
                      textAlign: TextAlign.center,
                    ),
            );
            return stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [next, const SizedBox(height: 8), back],
                  )
                : Row(
                    children: [
                      Expanded(flex: _entregaPresencial ? 10 : 1, child: back),
                      const SizedBox(width: 12),
                      Expanded(flex: _entregaPresencial ? 14 : 2, child: next),
                    ],
                  );
          },
        ),
      ),
    ),
  );

  Widget _produto() => _CardEtapa(
    key: const ValueKey(0),
    titulo: 'Informações do dispositivo',
    icon: Icons.phone_android_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('aviso_lgpd_limpeza_dados'),
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.secondary,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppShadows.subtle,
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 18,
                color: AppColors.primaryDark,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  avisoLimpezaDadosDispositivo,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const Key('btn_abrir_guia_catalogo'),
            onPressed: _abrirGuiaClassificacao,
            icon: const Icon(LucideIcons.bookOpen, size: 15),
            label: const Text('Buscar modelo ou como classificar'),
          ),
        ),
        CollectionField(
          'Tipo de dispositivo',
          required: true,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _tipoDispositivo,
            items: const [
              DropdownMenuItem(
                value: 'celular',
                child: Text('Celular / Smartphone'),
              ),
              DropdownMenuItem(value: 'computador', child: Text('Computador')),
              DropdownMenuItem(
                value: 'eletrodomestico',
                child: Text('Eletrodoméstico'),
              ),
            ],
            onChanged: (value) {
              setState(() {
                _tipoDispositivo = value!;
                _subcategoria = _subcategorias[value]!.first.$1;
              });
              _agendarSalvarRascunho();
            },
          ),
        ),
        const SizedBox(height: 16),
        CollectionField(
          'Categoria específica',
          required: true,
          child: DropdownButtonFormField<String>(
            key: ValueKey(_tipoDispositivo),
            isExpanded: true,
            initialValue: _subcategoria,
            items: _subcategorias[_tipoDispositivo]!
                .map(
                  (item) => DropdownMenuItem(
                    value: item.$1,
                    child: Text(item.$2),
                  ),
                )
                .toList(),
            onChanged: (value) {
              _subcategoria = value!;
              _agendarSalvarRascunho();
            },
          ),
        ),
        const SizedBox(height: 16),
        CollectionField(
          'Modelo ou nome',
          required: true,
          child: TextFormField(
            controller: _nome,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Ex.: Samsung Galaxy S20',
            ),
            validator: _obrigatorio,
          ),
        ),
        const SizedBox(height: 16),
        CollectionField(
          'Peso aproximado por unidade (kg)',
          required: !_pesoDesconhecido,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _peso,
                enabled: !_pesoDesconhecido,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  hintText: _pesoDesconhecido
                      ? 'Será aferido na entrega pela empresa'
                      : 'Ex.: 0,5',
                  suffixText: _pesoDesconhecido ? null : 'kg',
                  fillColor: _pesoDesconhecido
                      ? AppColors.canvas
                      : AppColors.background,
                ),
                validator: (value) {
                  if (_pesoDesconhecido) return null;
                  final peso = double.tryParse(
                    (value ?? '').replaceAll(',', '.'),
                  );
                  return peso == null || !peso.isFinite || peso <= 0
                      ? 'Informe um peso válido.'
                      : null;
                },
              ),
              const SizedBox(height: 10),
              AppTapScale(
                key: const Key('btn_nao_sei_peso'),
                onTap: () {
                  setState(() {
                    _pesoDesconhecido = !_pesoDesconhecido;
                    if (_pesoDesconhecido) _peso.clear();
                  });
                  _agendarSalvarRascunho();
                },
                scale: 0.97,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _pesoDesconhecido
                        ? AppColors.secondary
                        : AppColors.canvas,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _pesoDesconhecido
                            ? LucideIcons.circleCheck
                            : LucideIcons.scale,
                        size: 18,
                        color: _pesoDesconhecido
                            ? AppColors.primary
                            : AppColors.textLight,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Não sei o peso',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _pesoDesconhecido
                                    ? AppColors.primaryDark
                                    : AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'A empresa fará a aferição exata no recebimento.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CollectionPair(
          first: CollectionField(
            'Ano de fabricação',
            required: true,
            child: DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: _ano,
              items: [
                for (var ano = DateTime.now().year; ano >= 1990; ano--)
                  DropdownMenuItem(value: ano, child: Text('$ano')),
              ],
              onChanged: (value) {
                _ano = value!;
                _agendarSalvarRascunho();
              },
            ),
          ),
          second: CollectionField(
            'Quantidade',
            required: true,
            child: TextFormField(
              controller: _quantidadeInput,
              keyboardType: TextInputType.number,
              validator: (value) =>
                  (int.tryParse(value ?? '') ?? 0) < 1 ? 'Mínimo 1.' : null,
            ),
          ),
        ),
        const SizedBox(height: 16),
        CollectionField(
          'Estado e observações do produto (opcional)',
          child: TextFormField(
            controller: _observacoes,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Informe o estado do aparelho.',
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _fotos.length >= 5 ? null : _selecionarFotos,
          style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.surfaceSubtle,
            padding: const EdgeInsets.all(20),
            splashFactory: NoSplash.splashFactory,
          ),
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(
            _fotos.isEmpty
                ? 'Adicionar fotos'
                : _fotos.length >= 5
                ? 'Limite de 5 fotos atingido (5/5)'
                : 'Adicionar mais fotos (${_fotos.length}/5)',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Opcional. Até 5 fotos JPG, PNG ou WebP, com 5 MB cada.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_fotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _fotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final foto = _fotos[index];
                return _MiniaturaFoto(
                  foto: foto,
                  onVisualizar: () => _visualizarFoto(foto),
                  onRemover: () => setState(() => _fotos.remove(foto)),
                );
              },
            ),
          ),
        ],
        if (_entregaPresencial) ...[
          const SizedBox(height: 16),
          _campoContato(),
        ],
      ],
    ),
  );

  Widget _entrega() => _CardEtapa(
    key: const ValueKey(1),
    titulo: _tipoColeta == 'domiciliar'
        ? 'Contato e endereço da coleta'
        : 'Contato e local de entrega',
    icon: _tipoColeta == 'domiciliar'
        ? LucideIcons.house
        : LucideIcons.mapPin,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPillSegment<String>(
          options: const [
            AppSegmentOption(
              value: 'domiciliar',
              label: 'Em casa',
              icon: LucideIcons.house,
            ),
            AppSegmentOption(
              value: 'entrega_ponto',
              label: 'No ponto',
              icon: LucideIcons.mapPin,
            ),
          ],
          selected: _tipoColeta,
          onChanged: (value) {
            setState(() => _tipoColeta = value);
            _agendarSalvarRascunho();
          },
        ),
        const SizedBox(height: 18),
        _campoContato(),
        const SizedBox(height: 18),
        if (_tipoColeta == 'entrega_ponto') _selecaoPonto() else _endereco(),
      ],
    ),
  );

  Widget _campoContato() => CollectionField(
    'Nome para contato',
    required: true,
    child: TextFormField(
      controller: _contato,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(
        hintText: 'Quem acompanhará a entrega ou coleta?',
        prefixIcon: Icon(LucideIcons.user, size: 18),
      ),
      validator: _obrigatorio,
    ),
  );

  PontoColetaData? get _pontoSelecionado => ref
      .read(pontosColetaProvider)
      .valueOrNull
      ?.where((point) => point.id == _pontoId)
      .firstOrNull;

  Widget _resumoPonto() => ref
      .watch(pontosColetaProvider)
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (error, _) => CitizenError(
          error: error,
          onRetry: () => ref.invalidate(pontosColetaProvider),
        ),
        data: (_) => _pontoSelecionado == null
            ? const Text(
                'Ponto não encontrado. Toque em Trocar ponto para escolher outro.',
              )
            : PointDeliveryHeader(
                point: _pontoSelecionado!,
                scheduling: _etapa == 2,
              ),
      );

  Future<void> _trocarPonto() async {
    FocusScope.of(context).unfocus();
    final point = await Navigator.of(context).push<PontoColetaData>(
      MaterialPageRoute(
        builder: (_) => PontosScreen(selectionMode: true, selectedId: _pontoId),
      ),
    );
    if (!mounted || point == null) return;
    setState(() => _pontoId = point.id);
    _mudarEtapa(0);
  }

  Widget _selecaoPonto() => ref
      .watch(pontosColetaProvider)
      .when(
        loading: () => const CircularProgressIndicator(),
        error: (error, _) => Column(
          children: [
            const Text('Não foi possível carregar os pontos.'),
            TextButton(
              onPressed: () => ref.invalidate(pontosColetaProvider),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
        data: (pontos) => DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: pontos.any((p) => p.id == _pontoId) ? _pontoId : null,
          decoration: const InputDecoration(labelText: 'Ponto de coleta'),
          items: pontos
              .map(
                (ponto) => DropdownMenuItem(
                  value: ponto.id,
                  enabled: ponto.aceitaEntrega,
                  child: Text(ponto.nome, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (value) => _pontoId = value,
          validator: (value) => value == null ? 'Selecione um ponto.' : null,
        ),
      );

  Widget _endereco() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CollectionPair(
        first: CollectionField(
          'CEP',
          required: true,
          child: TextFormField(
            controller: _cep,
            keyboardType: TextInputType.number,
            inputFormatters: [cepInputFormatter()],
            onChanged: (value) {
              _cepDebounce?.cancel();
              final digitos = InputMasks.apenasDigitos(value);
              if (digitos.length == 8 &&
                  digitos != _ultimoCepConsultado &&
                  !_consultandoCep) {
                _cepDebounce = Timer(const Duration(milliseconds: 350), () {
                  if (!mounted) return;
                  if (InputMasks.apenasDigitos(_cep.text) == digitos &&
                      !_consultandoCep) {
                    _buscarCep(silencioso: true);
                  }
                });
              }
            },
            decoration: InputDecoration(
              hintText: '00000-000',
              suffixIcon: IconButton(
                tooltip: 'Buscar CEP',
                onPressed: _consultandoCep ? null : _buscarCep,
                icon: _consultandoCep
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.search, size: 18),
              ),
            ),
            validator: (value) =>
                InputMasks.apenasDigitos(value ?? '').length != 8
                ? 'CEP inválido.'
                : null,
          ),
        ),
        second: CollectionField(
          'Número',
          required: true,
          child: TextFormField(controller: _numero, validator: _obrigatorio),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Digite os 8 números do CEP para preenchimento automático ou informe manualmente.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
      CollectionField(
        'Endereço',
        required: true,
        child: TextFormField(
          controller: _logradouro,
          validator: _obrigatorio,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Rua ou avenida'),
        ),
      ),
      const SizedBox(height: 16),
      CollectionField(
        'Complemento (opcional)',
        child: TextFormField(
          controller: _complemento,
          decoration: const InputDecoration(
            hintText: 'Apartamento, bloco, casa…',
          ),
        ),
      ),
      const SizedBox(height: 16),
      CollectionPair(
        first: CollectionField(
          'UF',
          required: true,
          child: TextFormField(
            controller: _uf,
            maxLength: 2,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'Ex.: CE',
              counterText: '',
              suffixIcon: IconButton(
                key: const Key('btn_selecionar_uf'),
                tooltip: 'Selecionar estado',
                onPressed: _selecionarUf,
                icon: const Icon(LucideIcons.chevronDown, size: 18),
              ),
            ),
            validator: (value) =>
                RegExp(r'^[a-zA-Z]{2}$').hasMatch((value ?? '').trim())
                ? null
                : 'Informe a sigla do estado.',
          ),
        ),
        second: CollectionField(
          'Cidade',
          required: true,
          child: TextFormField(
            controller: _cidade,
            validator: _obrigatorio,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: 'Selecione ou digite',
              suffixIcon: IconButton(
                key: const Key('btn_selecionar_cidade'),
                tooltip: 'Selecionar cidade',
                onPressed: _carregandoCidades ? null : _selecionarCidade,
                icon: _carregandoCidades
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.chevronDown, size: 18),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      CollectionField(
        'Bairro',
        required: true,
        child: TextFormField(
          controller: _bairro,
          validator: _obrigatorio,
          textCapitalization: TextCapitalization.words,
        ),
      ),
      const SizedBox(height: 16),
      CollectionField(
        'Ponto de referência (opcional)',
        child: TextFormField(
          controller: _referencia,
          decoration: const InputDecoration(hintText: 'Ex.: próximo à praça'),
        ),
      ),
    ],
  );

  Future<void> _selecionarUf() async {
    FocusScope.of(context).unfocus();
    final atual = _uf.text.trim().toUpperCase();
    final escolhida = await AppSelectSheet.show<String>(
      context,
      title: 'Selecionar estado (UF)',
      searchable: true,
      searchHint: 'Buscar estado ou sigla...',
      selected: atual.length == 2 ? atual : null,
      options: estadosBrasil
          .map(
            (e) => AppSelectOption<String>(
              value: e.$1,
              label: '${e.$1} · ${e.$2}',
            ),
          )
          .toList(),
    );
    if (!mounted || escolhida == null) return;
    if (escolhida != atual) {
      _uf.text = escolhida;
      _cidade.clear();
    }
  }

  Future<void> _selecionarCidade() async {
    FocusScope.of(context).unfocus();
    final uf = _uf.text.trim().toUpperCase();
    if (uf.length != 2) {
      await _selecionarUf();
      if (!mounted || _uf.text.trim().length != 2) return;
    }
    setState(() => _carregandoCidades = true);
    final cidades = await BrLocationsService.listarCidades(_uf.text);
    if (!mounted) return;
    setState(() => _carregandoCidades = false);
    if (cidades.isEmpty) {
      _mensagem('Digite o nome da cidade manualmente.');
      return;
    }
    final escolhida = await AppSelectSheet.show<String>(
      context,
      title: 'Cidades de ${_uf.text.trim().toUpperCase()}',
      searchable: true,
      searchHint: 'Buscar cidade...',
      selected: _cidade.text.trim().isEmpty ? null : _cidade.text.trim(),
      options: cidades
          .map((nome) => AppSelectOption<String>(value: nome, label: nome))
          .toList(),
    );
    if (!mounted || escolhida == null) return;
    _cidade.text = escolhida;
  }

  Widget _agenda() => _CardEtapa(
    key: const ValueKey(2),
    titulo: _entregaPresencial
        ? 'Horário e revisão da entrega'
        : 'Agendamento e revisão',
    icon: Icons.calendar_month_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_tipoColeta == 'entrega_ponto' &&
            _pontoSelecionado != null &&
            _pontoSelecionado!.horarioResumo.isNotEmpty) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(14),
              boxShadow: AppShadows.subtle,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  LucideIcons.clock,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Horário de funcionamento do ponto',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _pontoSelecionado!.horarioResumo,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: AppColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(
            _entregaPresencial ? 'Dia da visita' : 'Data da entrega ou coleta',
          ),
          subtitle: Text(
            _data == null ? 'Selecione uma data' : AppFormatters.data(_data),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: _selecionarData,
        ),
        CollectionPair(
          first: _Horario(
            label: 'Disponível a partir de',
            value: _inicio,
            onTap: () => _selecionarHorario(true),
          ),
          second: _Horario(
            label: 'Disponível até',
            value: _fim,
            onTap: () => _selecionarHorario(false),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            _tipoColeta == 'domiciliar'
                ? 'Esta é a sua disponibilidade. A coleta depende do aceite da empresa e da confirmação do agendamento.'
                : 'Confira a disponibilidade do ponto. Acompanhe a confirmação do agendamento nos detalhes da solicitação.',
            style: const TextStyle(color: AppColors.primaryDark),
          ),
        ),
        const Divider(height: 30),
        Text('Resumo', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        _ResumoLinha('Produto', '${_quantidade}x ${_nome.text}'),
        _ResumoLinha('Categoria', _rotuloSubcategoria(_subcategoria)),
        _ResumoLinha(
          'Peso',
          _pesoDesconhecido
              ? 'Será aferido na entrega pela empresa'
              : '${_peso.text} kg por unidade',
        ),
        _ResumoLinha(
          'Entrega',
          _tipoColeta == 'domiciliar'
              ? 'Coleta domiciliar'
              : 'Entrega em ponto',
        ),
        if (_tipoColeta == 'entrega_ponto' && _pontoSelecionado != null)
          _ResumoLinha(
            'Ponto',
            '${_pontoSelecionado!.nome}\n${_pontoSelecionado!.endereco}',
          ),
        if (_tipoColeta == 'domiciliar')
          _ResumoLinha(
            'Endereço',
            '${_logradouro.text}, ${_numero.text}\n'
                '${_bairro.text} · ${_cidade.text}/${_uf.text.toUpperCase()}',
          ),
        _ResumoLinha('Contato', _contato.text),
        if (_fotos.isNotEmpty)
          _ResumoLinha('Fotos', '${_fotos.length} anexada(s)'),
      ],
    ),
  );

  void _avancar() {
    if (_enviando || _etapa >= 2) return;
    if ((_entregaPresencial || _etapa == 1) && _tipoColeta == 'entrega_ponto') {
      if (_pontoSelecionado?.aceitaEntrega != true) {
        _mensagem('Selecione um ponto de coleta disponível.', erro: true);
        return;
      }
    }
    if (_formKey.currentState?.validate() != true) return;
    _mudarEtapa(_entregaPresencial ? 2 : _etapa + 1);
  }

  void _mudarEtapa(int etapa) {
    FocusScope.of(context).unfocus();
    setState(() => _etapa = etapa);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _voltar() async {
    if (_enviando) return;
    if (_etapa > 0) {
      _mudarEtapa(_entregaPresencial ? 0 : _etapa - 1);
      return;
    }
    if (_temDadosPreenchidos) {
      await ref
          .read(solicitationDraftStorageProvider)
          .salvar(_montarRascunho());
      if (!mounted) return;
      final sair = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Seus dados ficarão salvos'),
          content: const Text(
            'Salvamos seu preenchimento em rascunho automaticamente para você continuar depois de onde parou.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Continuar editando'),
            ),
            ElevatedButton(
              key: const Key('rascunho_sair_btn'),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Sair e manter rascunho'),
            ),
          ],
        ),
      );
      if (sair != true || !mounted) return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _selecionarFotos() async {
    final restantes = 5 - _fotos.length;
    if (restantes <= 0) {
      _mensagem('Você já atingiu o limite de 5 fotos.', erro: true);
      return;
    }
    try {
      final selecionadas = await ImagePicker().pickMultiImage(imageQuality: 85);
      if (!mounted || selecionadas.isEmpty) return;
      final validas = <XFile>[];
      var excedeuTamanho = false;
      for (final foto in selecionadas) {
        if (await foto.length() > 5 * 1024 * 1024) {
          excedeuTamanho = true;
          continue;
        }
        validas.add(foto);
      }
      if (excedeuTamanho && validas.isEmpty) {
        _mensagem('Cada foto pode ter no máximo 5 MB.', erro: true);
        return;
      }
      final aproveitadas = validas.take(restantes).toList();
      if (mounted && aproveitadas.isNotEmpty) {
        setState(() => _fotos = [..._fotos, ...aproveitadas]);
      }
      if (validas.length > restantes) {
        _mensagem(
          'Limite de 5 fotos: foram adicionadas $restantes foto(s).',
        );
      } else if (excedeuTamanho) {
        _mensagem(
          'Algumas fotos ultrapassaram 5 MB e não foram anexadas.',
          erro: true,
        );
      }
    } catch (_) {
      _mensagem(
        'Não foi possível abrir as fotos. Tente novamente.',
        erro: true,
      );
    }
  }

  Future<void> _visualizarFoto(XFile foto) async {
    final bytes = await foto.readAsBytes();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4,
              child: Center(
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _buscarCep({bool silencioso = false}) async {
    _cepDebounce?.cancel();
    if (_consultandoCep) return;
    final cepDigitado = _cep.text;
    final digitosConsultados = InputMasks.apenasDigitos(cepDigitado);
    if (digitosConsultados.length != 8) {
      if (!silencioso) _mensagem('Informe um CEP válido.', erro: true);
      return;
    }
    _ultimoCepConsultado = digitosConsultados;
    setState(() => _consultandoCep = true);
    try {
      final endereco = await ref
          .read(citizenRepositoryProvider)
          .consultarCep(digitosConsultados);
      if (!mounted ||
          InputMasks.apenasDigitos(_cep.text) != digitosConsultados) {
        return;
      }
      _logradouro.text = endereco.logradouro;
      _bairro.text = endereco.bairro;
      _cidade.text = endereco.cidade;
      _uf.text = endereco.uf;
    } catch (error) {
      if (!silencioso) {
        _mensagem(
          error is ApiException
              ? error.mensagem
              : 'Não foi possível consultar o CEP.',
          erro: true,
        );
      }
    } finally {
      if (mounted) setState(() => _consultandoCep = false);
    }
  }

  Future<void> _selecionarData() async {
    final hoje = DateUtils.dateOnly(DateTime.now());
    final domiciliar = _tipoColeta == 'domiciliar';
    final janelas = _pontoSelecionado?.horarioFuncionamento ?? const [];
    bool diaValido(DateTime d) => ScheduleValidator.diaPermitido(
      d,
      domiciliar: domiciliar,
      janelasPonto: janelas,
    );
    var inicial = _data != null && !_data!.isBefore(hoje) && diaValido(_data!)
        ? _data!
        : hoje.add(const Duration(days: 1));
    for (var i = 0; i < 8 && !diaValido(inicial); i++) {
      inicial = inicial.add(const Duration(days: 1));
    }
    final data = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: hoje,
      lastDate: DateTime(hoje.year + 1),
      selectableDayPredicate: diaValido,
    );
    if (mounted && data != null) setState(() => _data = data);
  }

  Future<void> _selecionarHorario(bool inicio) async {
    final horario = await showTimePicker(
      context: context,
      initialTime: inicio
          ? _inicio ?? const TimeOfDay(hour: 9, minute: 0)
          : _fim ?? const TimeOfDay(hour: 11, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (mounted && horario != null) {
      setState(() => inicio ? _inicio = horario : _fim = horario);
    }
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    if (_tipoColeta == 'entrega_ponto' &&
        _pontoSelecionado?.aceitaEntrega != true) {
      _mensagem(
        'O ponto não está disponível. Escolha outro antes de enviar.',
        erro: true,
      );
      _mudarEtapa(_entregaPresencial ? 0 : 1);
      return;
    }
    if (_data == null || _inicio == null || _fim == null) {
      _mensagem('Selecione a data e a janela de horário.', erro: true);
      return;
    }
    final erroJanela = ScheduleValidator.validarJanela(
      data: _data!,
      inicio: _inicio!,
      fim: _fim!,
      domiciliar: _tipoColeta == 'domiciliar',
      janelasPonto: _pontoSelecionado?.horarioFuncionamento ?? const [],
    );
    if (erroJanela != null) {
      _mensagem(erroJanela, erro: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      final dataIso =
          '${_data!.year}-${_data!.month.toString().padLeft(2, '0')}-${_data!.day.toString().padLeft(2, '0')}';
      String hora(TimeOfDay value) =>
          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
      final detalhes = await ref
          .read(citizenRepositoryProvider)
          .criarSolicitacao(
            NovaSolicitacaoData(
              campos: {
                'tipo_dispositivo': _tipoDispositivo,
                'subcategoria': _subcategoria,
                'nome': _nome.text.trim(),
                'ano_fabricacao': _ano,
                'quantidade': _quantidade,
                'peso_kg': _pesoDesconhecido ? '' : _peso.text.trim(),
                'observacoes': _observacoes.text.trim(),
                'tipo_coleta': _tipoColeta,
                if (_tipoColeta == 'entrega_ponto') 'ponto_id': _pontoId,
                if (_tipoColeta == 'domiciliar') ...{
                  'cep': InputMasks.apenasDigitos(_cep.text),
                  'logradouro': _logradouro.text,
                  'numero': _numero.text,
                  'complemento': _complemento.text,
                  'bairro': _bairro.text,
                  'cidade': _cidade.text,
                  'uf': _uf.text.trim().toUpperCase(),
                  'referencia': _referencia.text,
                },
                'nome_contato': _contato.text,
                'data_coleta': dataIso,
                'horario_inicio': hora(_inicio!),
                'horario_fim': hora(_fim!),
              },
              fotos: _fotos,
            ),
          );
      if (!mounted) return;
      await ref.read(solicitationDraftStorageProvider).limpar();
      if (!mounted) return;
      ref.invalidate(solicitacoesProvider);
      ref.invalidate(dashboardControllerProvider);
      if (mounted) context.go('/solicitacoes/${detalhes.id}');
    } catch (error) {
      _mensagem(
        error is ApiException
            ? error.mensagem
            : 'Não foi possível criar a solicitação.',
        erro: true,
      );
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  String? _obrigatorio(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obrigatório.' : null;

  void _mensagem(String texto, {bool erro = false}) {
    if (!mounted) return;
    final actions =
        _actionsKey.currentContext?.findRenderObject() as RenderBox?;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          (actions?.size.height ?? 80) + 8,
        ),
        content: Text(texto),
        backgroundColor: erro ? AppColors.error : AppColors.success,
      ),
    );
  }
}

class _CardEtapa extends StatelessWidget {
  const _CardEtapa({
    required this.titulo,
    required this.child,
    this.icon,
    super.key,
  });
  final String titulo;
  final Widget child;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: AppColors.primary),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  titulo,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          child,
        ],
      ),
    ),
  );
}

class _Horario extends StatelessWidget {
  const _Horario({
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final TimeOfDay? value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: CollectionField(
      label,
      child: InputDecorator(
        decoration: const InputDecoration(
          suffixIcon: Icon(Icons.schedule, size: 20),
        ),
        child: Text(AppFormatters.hora(value)),
      ),
    ),
  );
}

class _ResumoLinha extends StatelessWidget {
  const _ResumoLinha(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        SizedBox(
          width: 90,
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

class _MiniaturaFoto extends StatelessWidget {
  const _MiniaturaFoto({
    required this.foto,
    required this.onVisualizar,
    required this.onRemover,
  });

  final XFile foto;
  final VoidCallback onVisualizar;
  final VoidCallback onRemover;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      GestureDetector(
        onTap: onVisualizar,
        child: Container(
          width: 86,
          height: 86,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppShadows.subtle,
          ),
          child: FutureBuilder<Uint8List>(
            future: foto.readAsBytes(),
            builder: (context, snapshot) => snapshot.hasData
                ? Image.memory(
                    snapshot.data!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.image_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                  )
                : const Center(
                    child: Icon(Icons.image_outlined, color: AppColors.primary),
                  ),
          ),
        ),
      ),
      Positioned(
        top: 4,
        right: 4,
        child: Material(
          color: Colors.black54,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onRemover,
            child: Tooltip(
              message: 'Remover ${foto.name}',
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
