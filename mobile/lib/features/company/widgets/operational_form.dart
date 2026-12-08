import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/schedule_validator.dart';
import '../../../shared/widgets/app_states.dart';
import '../company_controller.dart';

class OperationalForm extends ConsumerStatefulWidget {
  const OperationalForm({
    required this.title,
    required this.onSave,
    this.initialName = '',
    this.currentAddress,
    this.initialCapacity = 1000,
    this.initialRadius,
    this.initialHomeCollectionRadius,
    this.initialHomeCollection = true,
    this.initialCategories = const ['*'],
    this.initialSchedule = const [],
    super.key,
  });

  final String title;
  final String initialName;
  final String? currentAddress;
  final double initialCapacity;
  final double? initialRadius;
  final double? initialHomeCollectionRadius;
  final bool initialHomeCollection;
  final List<String> initialCategories;
  final List<JanelaFuncionamento> initialSchedule;
  final Future<void> Function(Map<String, dynamic> data) onSave;

  @override
  ConsumerState<OperationalForm> createState() => _OperationalFormState();
}

class _OperationalFormState extends ConsumerState<OperationalForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _cep = TextEditingController();
  final _street = TextEditingController();
  final _number = TextEditingController();
  final _complement = TextEditingController();
  final _neighborhood = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  late final TextEditingController _capacity;
  TextEditingController? _radius;
  TextEditingController? _homeRadius;
  late bool _homeCollection;
  late Set<String> _categorias;
  late String _presetHorario;
  bool _loadingCep = false;
  bool _saving = false;

  bool get _isEditing => widget.currentAddress != null;
  bool get _changingAddress => _cep.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    _capacity = TextEditingController(
      text: widget.initialCapacity.toStringAsFixed(1),
    );
    if (widget.initialRadius != null) {
      _radius = TextEditingController(
        text: widget.initialRadius!.toStringAsFixed(1),
      );
      _homeRadius = TextEditingController(
        text: (widget.initialHomeCollectionRadius ?? widget.initialRadius!)
            .toStringAsFixed(1),
      );
    }
    _homeCollection = widget.initialHomeCollection;
    _categorias = widget.initialCategories.isEmpty
        ? {'*'}
        : widget.initialCategories.toSet();
    _presetHorario = _detectarPreset(widget.initialSchedule);
  }

  static String _detectarPreset(List<JanelaFuncionamento> janelas) {
    if (janelas.isEmpty) return 'comercial';
    if (janelas.any((j) => j.diaSemana == 6)) return 'shopping';
    if (!janelas.any((j) => j.diaSemana == 5)) return 'seg_sex';
    return 'comercial';
  }

  List<JanelaFuncionamento> _janelasSelecionadas() => switch (_presetHorario) {
    'seg_sex' => ScheduleValidator.segundaASextaComercial,
    'shopping' => ScheduleValidator.todosOsDiasShopping,
    _ => ScheduleValidator.padraoComercial,
  };

  @override
  void dispose() {
    for (final controller in [
      _name,
      _cep,
      _street,
      _number,
      _complement,
      _neighborhood,
      _city,
      _state,
      _capacity,
      ?_radius,
      ?_homeRadius,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        shape: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      body: Form(
        key: _key,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppColors.secondary,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: AppShadows.subtle,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  _radius != null
                                      ? LucideIcons.warehouse
                                      : LucideIcons.mapPin,
                                  size: 18,
                                  color: AppColors.primaryDark,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _radius != null
                                        ? 'Base Operacional: unidade interna/galpão de onde sua equipe despacha veículos para coleta domiciliar e triagem. Não aparece como ponto público de entrega.'
                                        : 'Ponto de Coleta: endereço público exibido no mapa para o cidadão levar e entregar os equipamentos pessoalmente.',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'IDENTIFICAÇÃO',
                                  style: AppTextStyles.sectionEyebrow,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _name,
                                  enabled: !_saving,
                                  decoration: const InputDecoration(
                                    labelText: 'Nome',
                                  ),
                                  validator: _required,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ENDEREÇO',
                                  style: AppTextStyles.sectionEyebrow,
                                ),
                                if (_isEditing) ...[
                                  const SizedBox(height: 12),
                                  InputDecorator(
                                    decoration: const InputDecoration(
                                      labelText: 'Endereço atual',
                                    ),
                                    child: Text(widget.currentAddress!),
                                  ),
                                  const SizedBox(height: 7),
                                  const Text(
                                    'Para alterar o endereço, informe um novo CEP e complete os campos abaixo.',
                                    style: TextStyle(
                                      color: AppColors.textLight,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _cep,
                                        enabled: !_saving,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: _isEditing
                                              ? 'Novo CEP (opcional)'
                                              : 'CEP',
                                        ),
                                        validator: (value) {
                                          final digits = (value ?? '')
                                              .replaceAll(RegExp(r'\D'), '');
                                          if (_isEditing && digits.isEmpty) {
                                            return null;
                                          }
                                          return digits.length == 8
                                              ? null
                                              : 'Informe 8 dígitos.';
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: IconButton.filledTonal(
                                        tooltip: 'Buscar CEP',
                                        onPressed: _loadingCep || _saving
                                            ? null
                                            : _lookupCep,
                                        icon: _loadingCep
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(Icons.search),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _street,
                                  enabled: !_saving,
                                  decoration: const InputDecoration(
                                    labelText: 'Logradouro',
                                  ),
                                  validator: _addressRequired,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _number,
                                        enabled: !_saving,
                                        decoration: const InputDecoration(
                                          labelText: 'Número',
                                        ),
                                        validator: _addressRequired,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _complement,
                                        enabled: !_saving,
                                        decoration: const InputDecoration(
                                          labelText: 'Complemento',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _neighborhood,
                                  enabled: !_saving,
                                  decoration: const InputDecoration(
                                    labelText: 'Bairro',
                                  ),
                                  validator: _addressRequired,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: TextFormField(
                                        controller: _city,
                                        enabled: !_saving,
                                        decoration: const InputDecoration(
                                          labelText: 'Cidade',
                                        ),
                                        validator: _addressRequired,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _state,
                                        enabled: !_saving,
                                        maxLength: 2,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        decoration: const InputDecoration(
                                          labelText: 'UF',
                                          counterText: '',
                                        ),
                                        validator: _addressRequired,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'CAPACIDADE E OPERAÇÃO',
                                  style: AppTextStyles.sectionEyebrow,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _capacity,
                                  enabled: !_saving,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    labelText: 'Capacidade (kg)',
                                    suffixText: 'kg',
                                  ),
                                  validator: _positiveNumber,
                                ),
                                if (_radius != null) ...[
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const Key(
                                      'base_raio_atendimento_input',
                                    ),
                                    controller: _radius,
                                    enabled: !_saving,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Raio de atendimento da base (km)',
                                      helperText:
                                          'Área geral de cobertura operacional desta base.',
                                      suffixText: 'km',
                                    ),
                                    validator: _positiveNumber,
                                  ),
                                  const SizedBox(height: 8),
                                  SwitchListTile(
                                    key: const Key(
                                      'base_coleta_domiciliar_switch',
                                    ),
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'Realiza coleta domiciliar',
                                    ),
                                    subtitle: const Text(
                                      'Habilita o recebimento de oportunidades de retirada na casa do cidadão.',
                                    ),
                                    value: _homeCollection,
                                    onChanged: _saving
                                        ? null
                                        : (value) => setState(
                                            () => _homeCollection = value,
                                          ),
                                  ),
                                  if (_homeCollection &&
                                      _homeRadius != null) ...[
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      key: const Key(
                                        'base_raio_domiciliar_input',
                                      ),
                                      controller: _homeRadius,
                                      enabled: !_saving,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Raio de coleta domiciliar (km)',
                                        helperText:
                                            'Distância máxima que o veículo percorre para buscar equipamentos em casa.',
                                        suffixText: 'km',
                                      ),
                                      validator: _positiveNumber,
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'HORÁRIOS E CATEGORIAS ACEITAS',
                                  style: AppTextStyles.sectionEyebrow,
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _presetHorario,
                                  decoration: const InputDecoration(
                                    labelText: 'Horário de funcionamento',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'comercial',
                                      child: Text(
                                        'Seg–Sex 08h–18h · Sáb 08h–12h',
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'seg_sex',
                                      child: Text('Seg–Sex 09h–18h'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'shopping',
                                      child: Text(
                                        'Seg–Sáb 10h–20h · Dom 12h–18h',
                                      ),
                                    ),
                                  ],
                                  onChanged: _saving
                                      ? null
                                      : (v) {
                                          if (v != null) {
                                            setState(() => _presetHorario = v);
                                          }
                                        },
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Categorias aceitas',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    for (final entry in const [
                                      ('*', 'Todas'),
                                      ('celular', 'Celulares'),
                                      ('computador', 'Computadores'),
                                      ('eletrodomestico', 'Eletrodomésticos'),
                                    ])
                                      FilterChip(
                                        label: Text(entry.$2),
                                        selected: _categorias.contains(entry.$1),
                                        onSelected: _saving
                                            ? null
                                            : (selected) => setState(() {
                                                if (entry.$1 == '*') {
                                                  _categorias = {'*'};
                                                } else if (selected) {
                                                  _categorias.remove('*');
                                                  _categorias.add(entry.$1);
                                                } else {
                                                  _categorias.remove(entry.$1);
                                                  if (_categorias.isEmpty) {
                                                    _categorias = {'*'};
                                                  }
                                                }
                                              }),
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
                ],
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
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Salvar'),
                      ),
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

  Future<void> _lookupCep() async {
    final cepAtual = _cep.text;
    final digits = cepAtual.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) {
      _message('Informe um CEP válido.', error: true);
      return;
    }
    setState(() => _loadingCep = true);
    try {
      final data = await ref
          .read(companyRepositoryProvider)
          .consultarCep(digits);
      if (!mounted || _cep.text != cepAtual) return;
      _street.text = data['logradouro'] as String? ?? '';
      _neighborhood.text = data['bairro'] as String? ?? '';
      _city.text = data['cidade'] as String? ?? '';
      _state.text = data['uf'] as String? ?? '';
    } catch (error) {
      _message(
        error is ApiException
            ? error.mensagem
            : 'Não foi possível consultar o CEP.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _loadingCep = false);
    }
  }

  Future<void> _save() async {
    if (_key.currentState?.validate() != true) return;
    setState(() => _saving = true);
    try {
      final janelasJson = _janelasSelecionadas()
          .map((j) => j.toJson())
          .toList();
      final cats = _categorias.toList()..sort();
      await widget.onSave({
        'nome': _name.text.trim(),
        'capacidade_kg': _numberValue(_capacity.text),
        if (_radius != null) ...{
          'raio_atendimento_km': _numberValue(_radius!.text),
          'realiza_coleta_domiciliar': _homeCollection,
          'raio_coleta_domiciliar_km': _homeCollection && _homeRadius != null
              ? _numberValue(_homeRadius!.text)
              : null,
          'categorias_atendidas': cats,
          'disponibilidade': janelasJson,
        } else ...{
          'categorias_aceitas': cats,
          'horario_funcionamento': janelasJson,
        },
        if (!_isEditing || _changingAddress) ...{
          'cep': _cep.text,
          'logradouro': _street.text.trim(),
          'numero': _number.text.trim(),
          'complemento': _complement.text.trim(),
          'bairro': _neighborhood.text.trim(),
          'cidade': _city.text.trim(),
          'uf': _state.text.trim().toUpperCase(),
        },
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      _message(
        error is ApiException ? error.mensagem : 'Não foi possível salvar.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obrigatório.' : null;

  String? _addressRequired(String? value) {
    if (_isEditing && !_changingAddress) return null;
    return _required(value);
  }

  String? _positiveNumber(String? value) {
    final number = _numberValue(value ?? '');
    return number <= 0 ? 'Informe um valor maior que zero.' : null;
  }

  double _numberValue(String value) =>
      double.tryParse(value.replaceAll(',', '.')) ?? 0;

  void _message(String text, {required bool error}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.error : AppColors.success,
      ),
    );
  }
}
