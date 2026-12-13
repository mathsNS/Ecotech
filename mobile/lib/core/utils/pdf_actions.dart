import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../api/api_exception.dart';

import 'pdf_actions_io.dart'
    if (dart.library.js_interop) 'pdf_actions_web.dart'
    as impl;

String nomePdf(String documento, String id) {
  final codigo = id.length > 8 ? id.substring(0, 8) : id;
  return '$documento-${codigo.toUpperCase()}.pdf';
}

/// Reserva a aba durante o gesto do usuário, antes de aguardar a API.
Future<void> executarAcaoPdf(
  BuildContext context,
  String acao,
  String nomeArquivo,
  Future<Uint8List> Function() carregar,
) async {
  final previa = acao == 'visualizar' ? impl.PreviaPdf() : null;
  try {
    final bytes = await carregar();
    if (!context.mounted) return;
    if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      throw ApiException('O documento recebido não é um PDF válido.');
    }
    final box = context.findRenderObject();
    final tela = Offset.zero & MediaQuery.sizeOf(context);
    final area = box is RenderBox && box.hasSize
        ? (box.localToGlobal(Offset.zero) & box.size).intersect(tela)
        : tela;
    final origem = Rect.fromCenter(
      center: area.isEmpty ? tela.center : area.center,
      width: 1,
      height: 1,
    );
    if (previa != null) {
      await previa.abrir(bytes, nomeArquivo, origem);
    } else if (acao == 'baixar') {
      await impl.baixarPdfBytes(bytes, nomeArquivo, shareOrigin: origem);
    } else {
      await impl.compartilharPdfBytes(
        bytes,
        nomeArquivo,
        titulo: nomeArquivo,
        shareOrigin: origem,
      );
    }
  } finally {
    previa?.fecharSeVazia();
  }
}
