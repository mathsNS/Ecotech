import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/citizen/citizen_data.dart';

class CompanyDeliveryConfirmResult {
  const CompanyDeliveryConfirmResult({
    required this.codigo,
    required this.foto,
    required this.pesoKg,
    this.justificativa = '',
  });

  final String codigo;
  final XFile foto;
  final double pesoKg;
  final String justificativa;
}

/// Exibe o QR Code e código de contingência para o Cidadão apresentar na entrega.
Future<void> showCitizenDeliveryQrSheet(
  BuildContext context,
  ComprovanteEntregaData comprovante,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _CitizenDeliveryQrSheet(comprovante: comprovante),
);

/// Sheet para a Empresa confirmar recebimento bilateral (QR/código + foto obrigatória + peso).
/// Quando [onSubmit] é fornecido, a requisição é validada antes de fechar o sheet,
/// mantendo erros visíveis diretamente dentro do formulário.
Future<CompanyDeliveryConfirmResult?> showCompanyDeliveryConfirmSheet(
  BuildContext context, {
  double? estimatedWeight,
  Future<String?> Function(CompanyDeliveryConfirmResult result)? onSubmit,
}) => showModalBottomSheet<CompanyDeliveryConfirmResult>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _CompanyDeliveryConfirmSheet(
    estimatedWeight: estimatedWeight,
    onSubmit: onSubmit,
  ),
);

class _CitizenDeliveryQrSheet extends StatefulWidget {
  const _CitizenDeliveryQrSheet({required this.comprovante});
  final ComprovanteEntregaData comprovante;

  @override
  State<_CitizenDeliveryQrSheet> createState() =>
      _CitizenDeliveryQrSheetState();
}

class _CitizenDeliveryQrSheetState extends State<_CitizenDeliveryQrSheet> {
  bool _copiado = false;

  Future<void> _copiarCodigo() async {
    await Clipboard.setData(
      ClipboardData(text: widget.comprovante.codigoContingencia),
    );
    if (!mounted) return;
    setState(() => _copiado = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Código copiado com sucesso!')),
    );
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _copiado = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final comprovante = widget.comprovante;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Comprovante de entrega',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Apresente este QR Code ou o código de contingência ao coletor no momento da entrega.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: CustomPaint(
                size: const Size(184, 184),
                painter: _DeterministicQrPainter(comprovante.tokenQr),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CÓDIGO DE CONTINGÊNCIA',
                          style: AppTextStyles.sectionEyebrow,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          comprovante.codigoContingencia,
                          style: AppTextStyles.monoId.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Copiar código',
                    onPressed: _copiarCodigo,
                    icon: Icon(
                      _copiado ? Icons.check_rounded : Icons.copy_rounded,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _copiado
                  ? Container(
                      key: const ValueKey('codigo_copiado_badge'),
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: AppColors.successText,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Código copiado com sucesso!',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.successText,
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (comprovante.validoDe != null &&
                comprovante.validoAte != null) ...[
              const SizedBox(height: 10),
              Text(
                'Válido de ${AppFormatters.dataHoraTexto(comprovante.validoDe!)} '
                'até ${AppFormatters.dataHoraTexto(comprovante.validoAte!)}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fechar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeterministicQrPainter extends CustomPainter {
  const _DeterministicQrPainter(this.payload);
  final String payload;

  static const int _grid = 21;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.textDark;
    final cell = size.width / _grid;

    void drawFinder(int ox, int oy) {
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 7; x++) {
          final border = x == 0 || y == 0 || x == 6 || y == 6;
          final inner = x >= 2 && x <= 4 && y >= 2 && y <= 4;
          if (border || inner) {
            canvas.drawRect(
              Rect.fromLTWH((ox + x) * cell, (oy + y) * cell, cell, cell),
              paint,
            );
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(_grid - 7, 0);
    drawFinder(0, _grid - 7);

    var seed = 2166136261;
    for (final unit in payload.codeUnits) {
      seed = ((seed ^ unit) * 16777619) & 0x7fffffff;
    }

    bool inFinder(int x, int y) =>
        (x < 8 && y < 8) ||
        (x >= _grid - 8 && y < 8) ||
        (x < 8 && y >= _grid - 8);

    for (var y = 0; y < _grid; y++) {
      for (var x = 0; x < _grid; x++) {
        if (inFinder(x, y)) continue;
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        if ((seed >> 16) % 2 == 0) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DeterministicQrPainter oldDelegate) =>
      oldDelegate.payload != payload;
}

class _CompanyDeliveryConfirmSheet extends StatefulWidget {
  const _CompanyDeliveryConfirmSheet({this.estimatedWeight, this.onSubmit});
  final double? estimatedWeight;
  final Future<String?> Function(CompanyDeliveryConfirmResult result)? onSubmit;

  @override
  State<_CompanyDeliveryConfirmSheet> createState() =>
      _CompanyDeliveryConfirmSheetState();
}

class _CompanyDeliveryConfirmSheetState
    extends State<_CompanyDeliveryConfirmSheet> {
  final _codigo = TextEditingController();
  late final TextEditingController _peso;
  final _justificativa = TextEditingController();
  XFile? _foto;
  String? _erro;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _peso = TextEditingController(
      text: widget.estimatedWeight != null && widget.estimatedWeight! > 0
          ? widget.estimatedWeight!.toStringAsFixed(2)
          : '',
    );
    _peso.addListener(() => setState(() => _erro = null));
  }

  @override
  void dispose() {
    _codigo.dispose();
    _peso.dispose();
    _justificativa.dispose();
    super.dispose();
  }

  double? get _pesoVal =>
      double.tryParse(_peso.text.trim().replaceAll(',', '.'));

  bool get _divergenciaAlta {
    final est = widget.estimatedWeight;
    final atual = _pesoVal;
    if (est == null || est <= 0 || atual == null || atual <= 0) return false;
    return (((atual - est) / est) * 100).abs() >= 20.0;
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, inset + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Confirmar entrega (QR + Foto)',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Informe o código do cidadão, fotografe o equipamento no ato da entrega e confirme o peso.',
              style: TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _codigo,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Código QR ou contingência *',
                hintText: 'Ex.: ECO-7K9M2Q',
                prefixIcon: Icon(Icons.qr_code_scanner_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _peso,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Peso aferido (kg) *',
                suffixText: 'kg',
              ),
            ),
            if (_divergenciaAlta) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _justificativa,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Justificativa da divergência (>= 20%) *',
                ),
              ),
            ],
            const SizedBox(height: 12),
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
                    ? 'Fotografar equipamento na entrega *'
                    : 'Foto anexada: ${_foto!.name}',
              ),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: .35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.errorText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _erro!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.errorText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _enviando ? null : () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _enviando ? null : _confirmar,
                    child: Text(_enviando ? 'Validando...' : 'Validar entrega'),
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
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (mounted && imagem != null) {
      setState(() {
        _foto = imagem;
        _erro = null;
      });
    }
  }

  Future<void> _confirmar() async {
    final codigo = _codigo.text.trim();
    if (codigo.isEmpty) {
      setState(() => _erro = 'Informe o QR Code ou código de contingência.');
      return;
    }
    final peso = _pesoVal;
    if (peso == null || peso <= 0) {
      setState(() => _erro = 'Informe o peso aferido maior que zero.');
      return;
    }
    if (_divergenciaAlta && _justificativa.text.trim().isEmpty) {
      setState(
        () => _erro = 'Divergência >= 20% exige justificativa obrigatória.',
      );
      return;
    }
    if (_foto == null) {
      setState(
        () => _erro = 'É obrigatório anexar a foto do equipamento na entrega.',
      );
      return;
    }
    final result = CompanyDeliveryConfirmResult(
      codigo: codigo,
      foto: _foto!,
      pesoKg: peso,
      justificativa: _justificativa.text.trim(),
    );
    if (widget.onSubmit == null) {
      Navigator.pop(context, result);
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final erroServidor = await widget.onSubmit!(result);
    if (!mounted) return;
    if (erroServidor != null && erroServidor.isNotEmpty) {
      setState(() {
        _enviando = false;
        _erro = erroServidor;
      });
      return;
    }
    Navigator.pop(context, result);
  }
}
