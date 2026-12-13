import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

class PreviaPdf {
  Future<void> abrir(Uint8List bytes, String nome, Rect origem) =>
      compartilharPdfBytes(
        bytes,
        nome,
        titulo: 'Visualizar $nome',
        shareOrigin: origem,
      );

  void fecharSeVazia() {}
}

Future<bool> baixarPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  Rect? shareOrigin,
}) async {
  await compartilharPdfBytes(
    bytes,
    nomeArquivo,
    titulo: 'Salvar $nomeArquivo',
    shareOrigin: shareOrigin,
  );
  return true;
}

Future<void> compartilharPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  String titulo = 'MTR EcoTech',
  Rect? shareOrigin,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      title: titulo,
      files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
      fileNameOverrides: [nomeArquivo],
      sharePositionOrigin: shareOrigin,
    ),
  );
}
