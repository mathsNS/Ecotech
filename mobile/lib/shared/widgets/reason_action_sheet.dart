import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

Future<String?> showReasonActionSheet(
  BuildContext context, {
  required String title,
  required String description,
  required String confirmLabel,
  String hint = 'Descreva o motivo...',
  bool requiredReason = true,
  bool destructive = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ReasonActionSheet(
    title: title,
    description: description,
    confirmLabel: confirmLabel,
    hint: hint,
    requiredReason: requiredReason,
    destructive: destructive,
  ),
);

class _ReasonActionSheet extends StatefulWidget {
  const _ReasonActionSheet({
    required this.title,
    required this.description,
    required this.confirmLabel,
    required this.hint,
    required this.requiredReason,
    required this.destructive,
  });

  final String title;
  final String description;
  final String confirmLabel;
  final String hint;
  final bool requiredReason;
  final bool destructive;

  @override
  State<_ReasonActionSheet> createState() => _ReasonActionSheetState();
}

class _ReasonActionSheetState extends State<_ReasonActionSheet> {
  final _controller = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      8,
      20,
      MediaQuery.of(context).viewInsets.bottom + 24,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.description,
          style: const TextStyle(fontSize: 13, color: AppColors.textLight),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: widget.requiredReason ? 'Motivo *' : 'Motivo (opcional)',
            hintText: widget.hint,
            errorText: _erro,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Voltar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                style: widget.destructive
                    ? ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error,
                        foregroundColor: Colors.white,
                      )
                    : null,
                onPressed: _confirmar,
                child: Text(widget.confirmLabel),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  void _confirmar() {
    final motivo = _controller.text.trim();
    if (widget.requiredReason && motivo.isEmpty) {
      setState(() => _erro = 'Informe o motivo para continuar.');
      return;
    }
    Navigator.pop(context, motivo);
  }
}
