import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/formatters/app_formatters.dart';
import '../../../core/formatters/input_masks.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/finance/doacao_data.dart';
import '../../../data/finance/finance_data.dart';
import '../../../data/finance/pix_favorites_storage.dart';
import '../../../shared/widgets/app_controls.dart';
import 'wallet_balance_card.dart';

class WithdrawalRequest {
  const WithdrawalRequest({
    required this.cents,
    required this.method,
    required this.holder,
    this.chavePix = '',
    this.tipoChavePix = 'cpf',
    this.donationPercent = 0,
    this.donationCause = 'inclusao_digital',
  });
  final int cents;
  final MetodoSaqueData method;
  final String holder;
  final String chavePix;
  final String tipoChavePix;
  final int donationPercent;
  final String donationCause;

  int get donationCents {
    if (donationPercent <= 0) return 0;
    final calc = (cents * donationPercent / 100).round();
    if (calc < 100 || cents - calc < 100) return 0;
    return calc;
  }

  int get netWithdrawalCents => cents - donationCents;
}

class WithdrawalForm extends StatefulWidget {
  const WithdrawalForm({
    required this.wallet,
    required this.onContinue,
    this.initial,
    this.favoritesStorage,
    super.key,
  });
  final CarteiraData wallet;
  final WithdrawalRequest? initial;
  final ValueChanged<WithdrawalRequest> onContinue;
  final PixFavoritesStorage? favoritesStorage;

  @override
  State<WithdrawalForm> createState() => _WithdrawalFormState();
}

class _WithdrawalFormState extends State<WithdrawalForm> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  late final TextEditingController _amount;
  late final TextEditingController _holder;
  late final TextEditingController _chavePix;
  late final PixFavoritesStorage _favoritesStorage;
  String? _method;
  String _tipoChavePix = 'cpf';
  bool _salvarFavorita = false;
  int _doacaoPercentual = 0;
  String _doacaoCausa = 'inclusao_digital';
  List<PixFavoriteKey> _favoritas = const [];
  int get _balance => (widget.wallet.saldo * 100).round();

  @override
  void initState() {
    super.initState();
    _favoritesStorage = widget.favoritesStorage ?? PixFavoritesStorage();
    _amount = TextEditingController(
      text: _money(widget.initial?.cents ?? _balance),
    );
    _holder = TextEditingController(
      text: widget.initial?.holder ?? widget.wallet.titular.nome,
    );
    _chavePix = TextEditingController(text: widget.initial?.chavePix ?? '');
    _tipoChavePix = widget.initial?.tipoChavePix ?? 'cpf';
    _doacaoPercentual = widget.initial?.donationPercent ?? 0;
    _doacaoCausa = widget.initial?.donationCause ?? 'inclusao_digital';
    _method =
        widget.initial?.method.id ?? widget.wallet.metodos.firstOrNull?.id;
    _carregarFavoritas();
  }

  Future<void> _carregarFavoritas() async {
    final lista = await _favoritesStorage.listar();
    if (mounted) setState(() => _favoritas = lista);
  }

  Future<void> _colarChavePix() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = (data?.text ?? '').trim();
    if (!mounted) return;
    if (raw.isEmpty) {
      AppToast.show(context, 'Nada copiado na área de transferência.');
      return;
    }
    final formatada = switch (_tipoChavePix) {
      'cpf' => InputMasks.formatarCpf(raw),
      'telefone' => InputMasks.formatarTelefone(raw),
      _ => raw,
    };
    setState(() => _chavePix.text = formatada);
    AppToast.show(context, 'Chave Pix colada.', type: AppToastType.success);
  }

  TextInputType get _tecladoChavePix => switch (_tipoChavePix) {
    'cpf' => TextInputType.number,
    'telefone' => TextInputType.phone,
    'email' => TextInputType.emailAddress,
    _ => TextInputType.text,
  };

  List<TextInputFormatter>? get _formatadoresChavePix => switch (_tipoChavePix) {
    'cpf' => [cpfInputFormatter()],
    'telefone' => [phoneInputFormatter()],
    _ => null,
  };

  String get _hintChavePix => switch (_tipoChavePix) {
    'cpf' => '000.000.000-00',
    'email' => 'seuemail@exemplo.com',
    'telefone' => '(88) 99999-9999',
    _ => 'Cole sua chave aleatória',
  };

  String _money(int cents) =>
      (cents / 100).toStringAsFixed(2).replaceAll('.', ',');

  int? _parse(String value) {
    final text = value.trim();
    if (!RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(text)) return null;
    final parts = text.replaceAll(',', '.').split('.');
    final reais = int.tryParse(parts.first);
    if (reais == null || reais > _balance) return null;
    return reais * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  }

  @override
  void dispose() {
    _scroll.dispose();
    _amount.dispose();
    _holder.dispose();
    _chavePix.dispose();
    super.dispose();
  }

  Widget _card(List<Widget> children) => Card(
    margin: const EdgeInsets.only(top: 20),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 576),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    WalletBalanceCard(widget.wallet),
                    const SizedBox(height: 16),
                    const Text(
                      'Demonstração: registra o pedido, sem transferência de dinheiro.',
                    ),
                    _card([
                      Text(
                        'Quanto quer sacar?',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _amount,
                        style: Theme.of(context).textTheme.headlineSmall,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Valor do saque',
                          prefixText: 'R\$ ',
                        ),
                        validator: (value) {
                          final cents = _parse(value ?? '');
                          if (cents == null || cents <= 0) {
                            return 'Informe um valor positivo com até 2 casas decimais.';
                          }
                          if (cents > _balance) {
                            return 'O valor excede o saldo disponível.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns =
                              MediaQuery.textScalerOf(context).scale(14) > 20
                              ? 2
                              : 4;
                          final width =
                              (constraints.maxWidth - 8 * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final percent in [25, 50, 75, 100])
                                SizedBox(
                                  width: width,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      shape: const StadiumBorder(),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                    ),
                                    onPressed: () => _amount.text = _money(
                                      _balance * percent ~/ 100,
                                    ),
                                    child: Text(
                                      percent == 100 ? 'Tudo' : '$percent%',
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ]),
                    _card([
                      Text(
                        'Receber por',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      if (widget.wallet.metodos.isEmpty)
                        const Text('Nenhum método disponível no momento.')
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final method in widget.wallet.metodos)
                              ChoiceChip(
                                avatar: Icon(
                                  method.id == 'Pix'
                                      ? Icons.pix
                                      : Icons.account_balance_outlined,
                                  size: 20,
                                ),
                                showCheckmark: false,
                                selectedColor: AppColors.secondary,
                                padding: const EdgeInsets.all(12),
                                label: Text(method.nome),
                                selected: method.id == _method,
                                onSelected: (_) =>
                                    setState(() => _method = method.id),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _holder,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Titular'),
                        validator: (value) => (value?.trim().length ?? 0) < 3
                            ? 'Informe o nome completo.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      if (_method == 'Pix') ...[
                        const Text(
                          'TIPO DA CHAVE PIX',
                          style: AppTextStyles.sectionEyebrow,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final tipo in const [
                              ('cpf', 'CPF'),
                              ('email', 'E-mail'),
                              ('telefone', 'Telefone'),
                              ('aleatoria', 'Aleatória'),
                            ])
                              ChoiceChip(
                                key: Key('pix_tipo_${tipo.$1}'),
                                label: Text(tipo.$2),
                                selected: _tipoChavePix == tipo.$1,
                                showCheckmark: false,
                                selectedColor: AppColors.primary,
                                backgroundColor: AppColors.canvas,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _tipoChavePix == tipo.$1
                                      ? Colors.white
                                      : AppColors.textDark,
                                ),
                                onSelected: (_) => setState(() {
                                  if (_tipoChavePix != tipo.$1) {
                                    _tipoChavePix = tipo.$1;
                                    _chavePix.clear();
                                  }
                                }),
                              ),
                          ],
                        ),
                        if (_favoritas.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'CHAVES FAVORITAS',
                            style: AppTextStyles.sectionEyebrow,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final fav in _favoritas)
                                InputChip(
                                  avatar: const Icon(
                                    LucideIcons.star,
                                    size: 14,
                                    color: AppColors.goldText,
                                  ),
                                  label: Text(
                                    '${fav.rotuloTipo}: ${fav.chave}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  backgroundColor: AppColors.goldSoft,
                                  onPressed: () => setState(() {
                                    _tipoChavePix = fav.tipo;
                                    _chavePix.text = fav.chave;
                                  }),
                                  onDeleted: () async {
                                    final atualizadas = await _favoritesStorage
                                        .remover(fav.chave);
                                    if (mounted) {
                                      setState(() => _favoritas = atualizadas);
                                    }
                                  },
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          key: ValueKey('pix_input_$_tipoChavePix'),
                          controller: _chavePix,
                          keyboardType: _tecladoChavePix,
                          inputFormatters: _formatadoresChavePix,
                          decoration: InputDecoration(
                            labelText: 'Chave Pix (opcional no piloto)',
                            hintText: _hintChavePix,
                            suffixIcon: TextButton.icon(
                              key: const Key('pix_colar_btn'),
                              onPressed: _colarChavePix,
                              icon: const Icon(
                                LucideIcons.clipboardPaste,
                                size: 15,
                              ),
                              label: const Text(
                                'Colar',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          key: const Key('pix_salvar_favorita_check'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: AppColors.primary,
                          value: _salvarFavorita,
                          title: const Text(
                            'Salvar chave Pix como favorita',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onChanged: (v) =>
                              setState(() => _salvarFavorita = v ?? false),
                        ),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        'Repasse Pix controlado pela equipe EcoTech após confirmação da empresa.',
                      ),
                    ]),
                    _card([
                      const Row(
                        children: [
                          Icon(
                            LucideIcons.heartHandshake,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Doar parte deste saque (opcional)',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Destine uma pequena porcentagem para uma causa socioambiental e ganhe +5 EcoPoints por real doado.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textLight,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final pct in const [0, 5, 10])
                            ChoiceChip(
                              key: Key('saque_doacao_pct_$pct'),
                              label: Text(pct == 0 ? 'Não doar' : '$pct%'),
                              selected: _doacaoPercentual == pct,
                              showCheckmark: false,
                              selectedColor: AppColors.primary,
                              backgroundColor: AppColors.canvas,
                              side: BorderSide.none,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _doacaoPercentual == pct
                                    ? Colors.white
                                    : AppColors.textDark,
                              ),
                              onSelected: (_) =>
                                  setState(() => _doacaoPercentual = pct),
                            ),
                        ],
                      ),
                      if (_doacaoPercentual > 0) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: const Key('saque_doacao_causa'),
                          isExpanded: true,
                          initialValue: _doacaoCausa,
                          decoration: const InputDecoration(
                            labelText: 'Causa beneficiada',
                          ),
                          items: [
                            for (final c in causasDoacaoPadrao)
                              DropdownMenuItem(value: c.$1, child: Text(c.$2)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _doacaoCausa = v);
                          },
                        ),
                        Builder(
                          builder: (_) {
                            final parsed = _parse(_amount.text) ?? 0;
                            final doacaoC =
                                (parsed * _doacaoPercentual / 100).round();
                            if (doacaoC < 100 || parsed - doacaoC < 100) {
                              return const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                  'A doação opcional requer pelo menos R\$ 1,00 destinados.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textLight,
                                  ),
                                ),
                              );
                            }
                            final pixC = parsed - doacaoC;
                            final bonus = ((doacaoC / 100) * 5).round().clamp(
                              5,
                              999999,
                            );
                            return Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                'Você recebe: ${AppFormatters.moeda(pixC / 100)} · Doação: ${AppFormatters.moeda(doacaoC / 100)} (+$bonus EcoPoints)',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ]),
                    const SizedBox(height: 16),
                    Text(
                      'Saldo disponível: ${AppFormatters.moeda(widget.wallet.saldo)}',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _method == null || _balance <= 0
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      FocusScope.of(context).unfocus();
                      final chave = _chavePix.text.trim();
                      if (_method == 'Pix' &&
                          _salvarFavorita &&
                          chave.isNotEmpty) {
                        final atualizadas = await _favoritesStorage.salvar(
                          PixFavoriteKey(tipo: _tipoChavePix, chave: chave),
                        );
                        if (mounted) {
                          setState(() => _favoritas = atualizadas);
                        }
                      }
                      if (!mounted) return;
                      widget.onContinue(
                        WithdrawalRequest(
                          cents: _parse(_amount.text)!,
                          method: widget.wallet.metodos.firstWhere(
                            (m) => m.id == _method,
                          ),
                          holder: _holder.text.trim(),
                          chavePix: _method == 'Pix' ? chave : '',
                          tipoChavePix: _tipoChavePix,
                          donationPercent: _doacaoPercentual,
                          donationCause: _doacaoCausa,
                        ),
                      );
                    },
              child: const Text('Revisar saque'),
            ),
          ),
        ),
      ],
    ),
  );
}
