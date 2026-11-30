import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';

class AuditedWeightResult {
  const AuditedWeightResult({
    required this.pesoKg,
    this.justificativa = '',
    this.foto,
  });

  final double pesoKg;
  final String justificativa;
  final XFile? foto;
}

/// Bottom sheet auditado para aferição de peso (exige justificativa e foto se divergência >= 20%).
Future<AuditedWeightResult?> showAuditedWeightSheet(
  BuildContext context, {
  String title = 'Confirmar recebimento',
  String? description,
  double? initialWeight,
  double? estimatedWeight,
}) => showModalBottomSheet<AuditedWeightResult>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _WeightConfirmationSheet(
    title: title,
    description: description,
    initialWeight: initialWeight,
    estimatedWeight: estimatedWeight,
  ),
);

/// Bottom sheet reutilizável para aferição simples de peso.
Future<double?> showWeightConfirmationSheet(
  BuildContext context, {
  String title = 'Confirmar recebimento',
  String? description,
  double? initialWeight,
}) async {
  final res = await showAuditedWeightSheet(
    context,
    title: title,
    description: description,
    initialWeight: initialWeight,
  );
  return res?.pesoKg;
}

class _WeightConfirmationSheet extends StatefulWidget {
  const _WeightConfirmationSheet({
    required this.title,
    this.description,
    this.initialWeight,
    this.estimatedWeight,
  });

  final String title;
  final String? description;
  final double? initialWeight;
  final double? estimatedWeight;

  @override
  State<_WeightConfirmationSheet> createState() =>
      _WeightConfirmationSheetState();
}

class _WeightConfirmationSheetState extends State<_WeightConfirmationSheet> {
  late final TextEditingController _controller;
  final _justificativa = TextEditingController();
  XFile? _foto;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialWeight != null && widget.initialWeight! > 0
          ? widget.initialWeight!.toStringAsFixed(2)
          : '',
    );
    _controller.addListener(() => setState(() => _erro = null));
  }

  @override
  void dispose() {
    _controller.dispose();
    _justificativa.dispose();
    super.dispose();
  }

  double? get _pesoAtual =>
      double.tryParse(_controller.text.trim().replaceAll(',', '.'));

  double? get _divergenciaPct {
    final est = widget.estimatedWeight;
    final atual = _pesoAtual;
    if (est == null || est <= 0 || atual == null || atual <= 0) return null;
    return ((atual - est) / est) * 100.0;
  }

  bool get _exigeEvidencia {
    final pct = _divergenciaPct;
    return pct != null && pct.abs() >= 20.0;
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final pct = _divergenciaPct;
    return SafeArea(
      child: SingleChildScrollView(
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
            if (_exigeEvidencia && pct != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Divergência de ${pct > 0 ? '+' : ''}${pct.toStringAsFixed(1)}% em relação ao peso estimado. Informe a justificativa e anexe a foto da balança.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.warningText,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _justificativa,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Justificativa da divergência *',
                  hintText: 'Ex.: Equipamento com bateria/fonte adicional...',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _selecionarFoto,
                icon: Icon(
                  _foto == null
                      ? Icons.camera_alt_outlined
                      : Icons.check_circle_outline,
                  size: 18,
                ),
                label: Text(
                  _foto == null
                      ? 'Anexar foto da pesagem *'
                      : 'Foto anexada: ${_foto!.name}',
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

  Future<void> _selecionarFoto() async {
    final imagem = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (mounted && imagem != null) {
      setState(() {
        _foto = imagem;
        _erro = null;
      });
    }
  }

  void _confirmar() {
    final peso = _pesoAtual;
    if (peso == null || !peso.isFinite || peso <= 0) {
      setState(() => _erro = 'Informe um peso maior que zero.');
      return;
    }
    if (_exigeEvidencia) {
      if (_justificativa.text.trim().isEmpty) {
        setState(
          () => _erro = 'Divergência >= 20% exige justificativa obrigatória.',
        );
        return;
      }
      if (_foto == null) {
        setState(
          () => _erro = 'Divergência >= 20% exige foto obrigatória da balança.',
        );
        return;
      }
    }
    Navigator.pop(
      context,
      AuditedWeightResult(
        pesoKg: peso,
        justificativa: _justificativa.text.trim(),
        foto: _foto,
      ),
    );
  }
}
