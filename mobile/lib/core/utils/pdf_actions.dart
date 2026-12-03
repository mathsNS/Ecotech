import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'pdf_actions_io.dart'
    if (dart.library.js_interop) 'pdf_actions_web.dart'
    as impl;

/// Abre prévia do PDF (nova aba no Web ou folha de abertura no mobile).
Future<bool> visualizarPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  Rect? shareOrigin,
}) => impl.visualizarPdfBytes(bytes, nomeArquivo, shareOrigin: shareOrigin);

/// Dispara download direto do PDF no Web ou compartilhamento/salvamento no mobile.
Future<bool> baixarPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  Rect? shareOrigin,
}) => impl.baixarPdfBytes(bytes, nomeArquivo, shareOrigin: shareOrigin);

/// Compartilha o PDF via sheet nativo do sistema.
Future<void> compartilharPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  String titulo = 'MTR EcoTech',
  Rect? shareOrigin,
}) => impl.compartilharPdfBytes(
  bytes,
  nomeArquivo,
  titulo: titulo,
  shareOrigin: shareOrigin,
);
