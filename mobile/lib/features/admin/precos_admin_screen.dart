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
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_states.dart';
import '../communication/widgets/communication_actions.dart';
import '../company/widgets/company_states.dart';
import 'admin_controller.dart';
import 'widgets/admin_navigation.dart';

class PrecosAdminScreen extends ConsumerWidget {
  const PrecosAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(precosAdminProvider);
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: AppBar(
          backgroundColor: AppColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Tabela de preços',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
          ),
          actions: const [CommunicationActions()],
        ),
        bottomNavigationBar: const AdminNavigation(selectedIndex: 4),
        body: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => CompanyError(
            error: error,
            onRetry: () => ref.invalidate(precosAdminProvider),
          ),
          data: (precos) {
            final categorias = <String, List<PrecoAdminData>>{};
            for (final preco in precos) {
              categorias.putIfAbsent(preco.categoria, () => []).add(preco);
            }
            return RefreshIndicator(
              onRefresh: () => ref.refresh(precosAdminProvider.future),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 124),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _LegendaPrecos(),
                          const SizedBox(height: 18),
                          for (final categoria in categorias.entries) ...[
                            Text(
                              _rotulo(categoria.key).toUpperCase(),
                              style: AppTextStyles.sectionEyebrow,
                            ),
                            const SizedBox(height: 8),
                            ...categoria.value.map(
                              (preco) => _PrecoCard(
                                preco,
                                onEditar: () => _editar(context, ref, preco),
                              ),
                            ),
                            const SizedBox(height: 14),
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
      ),
    );
  }

  Future<void> _editar(
    BuildContext context,
    WidgetRef ref,
    PrecoAdminData preco,
  ) async {
    final valores = await showDialog<({double base, double minimo})>(
      context: context,
      builder: (_) => _EditarPrecoDialog(preco),
    );
    if (valores == null || !context.mounted) return;
    try {
      await ref.read(adminRepositoryProvider).atualizarPreco(
        subcategoria: preco.subcategoria,
        valorBase: valores.base,
        valorMinimo: valores.minimo,
      );
      if (context.mounted) {
        ref.invalidate(precosAdminProvider);
        AppToast.show(
          context,
          'Preço atualizado com sucesso.',
          type: AppToastType.success,
        );
      }
    } catch (error) {
      if (context.mounted) {
        AppToast.show(
          context,
          error is ApiException
              ? error.mensagem
              : 'Não foi possível atualizar o preço.',
          type: AppToastType.error,
        );
      }
    }
  }
}

class _LegendaPrecos extends StatelessWidget {
  const _LegendaPrecos();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: AppColors.secondary,
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.subtle,
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(LucideIcons.info, size: 19, color: AppColors.primary),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Funcionando usa 100% do valor base; defeito leve 40%; defeito grave 15%; sucata usa o valor mínimo. Propostas acima de 150% exigem aprovação.',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.textDark,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PrecoCard extends StatelessWidget {
  const _PrecoCard(this.preco, {required this.onEditar});
  final PrecoAdminData preco;
  final VoidCallback onEditar;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _rotulo(preco.subcategoria),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.textDark,
                ),
              ),
            ),
            AppTapScale(
              semanticLabel: 'Editar',
              onTap: onEditar,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.pencil,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _Valor('Funcionando', preco.valorBase)),
            const SizedBox(width: 8),
            Expanded(child: _Valor('Sucata', preco.valorMinimo)),
            const SizedBox(width: 8),
            Expanded(child: _Valor('Limite', preco.limiteOverride)),
          ],
        ),
      ],
    ),
  );
}

class _Valor extends StatelessWidget {
  const _Valor(this.rotulo, this.valor);
  final String rotulo;
  final double valor;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(12),
      boxShadow: AppShadows.subtle,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppFormatters.moeda(valor),
            maxLines: 1,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: AppColors.textDark,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          rotulo,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textLight,
          ),
        ),
      ],
    ),
  );
}

class _EditarPrecoDialog extends StatefulWidget {
  const _EditarPrecoDialog(this.preco);
  final PrecoAdminData preco;
  @override
  State<_EditarPrecoDialog> createState() => _EditarPrecoDialogState();
}

class _EditarPrecoDialogState extends State<_EditarPrecoDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _base;
  late final TextEditingController _minimo;

  @override
  void initState() {
    super.initState();
    _base = TextEditingController(text: widget.preco.valorBase.toStringAsFixed(2).replaceAll('.', ','));
    _minimo = TextEditingController(text: widget.preco.valorMinimo.toStringAsFixed(2).replaceAll('.', ','));
  }

  @override
  void dispose() {
    _base.dispose();
    _minimo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Editar ${_rotulo(widget.preco.subcategoria)}'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _base,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor base', prefixText: 'R\$ '),
            validator: (value) => (_numero(value) ?? 0) <= 0 ? 'Informe um valor positivo.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _minimo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor mínimo de sucata', prefixText: 'R\$ '),
            validator: (value) {
              final minimo = _numero(value);
              final base = _numero(_base.text);
              if (minimo == null || minimo < 0) return 'Informe um valor válido.';
              if (base != null && minimo >= base) return 'O mínimo deve ser menor que o valor base.';
              return null;
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      ElevatedButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, (base: _numero(_base.text)!, minimo: _numero(_minimo.text)!));
        },
        child: const Text('Salvar'),
      ),
    ],
  );

  static double? _numero(String? valor) =>
      double.tryParse((valor ?? '').replaceAll(',', '.'));
}

String _rotulo(String valor) {
  final texto = valor.replaceAll('_', ' ');
  return texto.isEmpty ? texto : '${texto[0].toUpperCase()}${texto.substring(1)}';
}
