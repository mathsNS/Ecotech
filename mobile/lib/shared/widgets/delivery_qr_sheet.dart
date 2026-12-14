import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import 'app_states.dart';
import '../../core/theme/app_theme.dart';
import '../../data/citizen/citizen_data.dart';
import 'qr_scanner_screen.dart';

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
  Future<String?> Function()? onScanQr,
}) => showModalBottomSheet<CompanyDeliveryConfirmResult>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _CompanyDeliveryConfirmSheet(
    estimatedWeight: estimatedWeight,
    onSubmit: onSubmit,
    onScanQr: onScanQr,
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
                boxShadow: AppShadows.card,
              ),
              child: QrImageView(
                key: const Key('citizen_delivery_qr_image'),
                data: comprovante.tokenQr.isEmpty
                    ? comprovante.codigoContingencia
                    : comprovante.tokenQr,
                version: QrVersions.auto,
                size: 196,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppColors.primaryDark,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AppColors.textDark,
                ),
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

class _CompanyDeliveryConfirmSheet extends StatefulWidget {
  const _CompanyDeliveryConfirmSheet({
    this.estimatedWeight,
    this.onSubmit,
    this.onScanQr,
  });
  final double? estimatedWeight;
  final Future<String?> Function(CompanyDeliveryConfirmResult result)? onSubmit;
  final Future<String?> Function()? onScanQr;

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
  bool _qrLido = false;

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
              'Escaneie o QR Code do cidadão pela câmera ou digite o código curto ECO-XXXXXX, fotografe o equipamento e confirme o peso.',
              style: TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              key: const Key('btn_escanear_qr_camera'),
              onPressed: _enviando ? null : _escanearQr,
              icon: const Icon(LucideIcons.scanLine, size: 18),
              label: const Text('Escanear QR Code pela câmera'),
            ),
            if (_qrLido) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('qr_lido_badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(
                      LucideIcons.circleCheck,
                      size: 16,
                      color: AppColors.successText,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'QR Code lido com sucesso pela câmera!',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.successText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('confirmacao_codigo_input'),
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
            if (_erro == mensagemSemConexao)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: AppOfflineMessage(),
              )
            else if (_erro != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppShadows.subtle,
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

  Future<void> _escanearQr() async {
    final lido = widget.onScanQr != null
        ? await widget.onScanQr!()
        : await Navigator.of(context).push<String>(
            MaterialPageRoute<String>(builder: (_) => const QrScannerScreen()),
          );
    if (!mounted || lido == null || lido.trim().isEmpty) return;
    setState(() {
      _codigo.text = lido.trim();
      _qrLido = true;
      _erro = null;
    });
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
