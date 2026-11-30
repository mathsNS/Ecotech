import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Bottom sheet reutilizável para aferição de peso na empresa (Operações e Pontos).
Future<double?> showWeightConfirmationSheet(
  BuildContext context, {
  String title = 'Confirmar recebimento',
  String? description,
  double? initialWeight,
}) => showModalBottomSheet<double>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _WeightConfirmationSheet(
    title: title,
    description: description,
    initialWeight: initialWeight,
  ),
);

class _WeightConfirmationSheet extends StatefulWidget {
  const _WeightConfirmationSheet({
    required this.title,
    this.description,
    this.initialWeight,
  });

  final String title;
  final String? description;
  final double? initialWeight;

  @override
  State<_WeightConfirmationSheet> createState() =>
      _WeightConfirmationSheetState();
}

class _WeightConfirmationSheetState extends State<_WeightConfirmationSheet> {
  late final TextEditingController _controller;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialWeight != null && widget.initialWeight! > 0
          ? widget.initialWeight!.toStringAsFixed(2)
          : '',
    );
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
        padding: EdgeInsets.fromLTRB(20, 4, 20, inset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.scale_outlined,
                    color: AppColors.primaryDark,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.description != null) ...[
              const SizedBox(height: 10),
              Text(
                widget.description!,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textLight,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Peso aferido (kg)',
                hintText: 'Ex.: 2,50',
                suffixText: 'kg',
                errorText: _erro,
              ),
              onSubmitted: (_) => _confirmar(),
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
                  child: ElevatedButton(
                    onPressed: _confirmar,
                    child: const Text('Confirmar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmar() {
    final peso = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (peso == null || !peso.isFinite || peso <= 0) {
      setState(() => _erro = 'Informe um peso maior que zero.');
      return;
    }
    Navigator.pop(context, peso);
  }
}
