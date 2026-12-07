import 'package:flutter/services.dart';

/// Utilitários de limpeza e máscaras automáticas para documentos e endereços BR.
class InputMasks {
  InputMasks._();

  static String apenasDigitos(String valor) =>
      valor.replaceAll(RegExp(r'\D'), '');

  static String limparCnpj(String valor) =>
      valor.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();

  static String formatarCpf(String valor) {
    final d = apenasDigitos(valor);
    final limitado = d.length > 11 ? d.substring(0, 11) : d;
    final buf = StringBuffer();
    for (var i = 0; i < limitado.length; i++) {
      if (i == 3 || i == 6) buf.write('.');
      if (i == 9) buf.write('-');
      buf.write(limitado[i]);
    }
    return buf.toString();
  }

  /// Formata CNPJ numérico ou alfanumérico (padrão RFB 2026: XX.XXX.XXX/XXXX-XX).
  static String formatarCnpj(String valor) {
    final c = limparCnpj(valor);
    final limitado = c.length > 14 ? c.substring(0, 14) : c;
    final buf = StringBuffer();
    for (var i = 0; i < limitado.length; i++) {
      if (i == 2 || i == 5) buf.write('.');
      if (i == 8) buf.write('/');
      if (i == 12) buf.write('-');
      buf.write(limitado[i]);
    }
    return buf.toString();
  }

  static String formatarCep(String valor) {
    final d = apenasDigitos(valor);
    final limitado = d.length > 8 ? d.substring(0, 8) : d;
    if (limitado.length <= 5) return limitado;
    return '${limitado.substring(0, 5)}-${limitado.substring(5)}';
  }

  static String formatarTelefone(String valor) {
    final d = apenasDigitos(valor);
    final limitado = d.length > 11 ? d.substring(0, 11) : d;
    if (limitado.isEmpty) return '';
    if (limitado.length <= 2) return '($limitado';
    final ddd = limitado.substring(0, 2);
    final resto = limitado.substring(2);
    if (resto.length <= 4) return '($ddd) $resto';
    if (limitado.length <= 10) {
      return '($ddd) ${resto.substring(0, 4)}-${resto.substring(4)}';
    }
    return '($ddd) ${resto.substring(0, 5)}-${resto.substring(5)}';
  }
}

class _MaskFormatter extends TextInputFormatter {
  const _MaskFormatter(this._format);

  final String Function(String raw) _format;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = _format(newValue.text);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

TextInputFormatter cpfInputFormatter() =>
    const _MaskFormatter(InputMasks.formatarCpf);

TextInputFormatter cnpjInputFormatter() =>
    const _MaskFormatter(InputMasks.formatarCnpj);

TextInputFormatter cepInputFormatter() =>
    const _MaskFormatter(InputMasks.formatarCep);

TextInputFormatter phoneInputFormatter() =>
    const _MaskFormatter(InputMasks.formatarTelefone);
