import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

@JS('Blob')
extension type _JsBlob._(JSObject _) implements JSObject {
  external factory _JsBlob(JSArray<JSAny> parts, _JsBlobOptions options);
}

extension type _JsBlobOptions._(JSObject _) implements JSObject {
  external factory _JsBlobOptions({String type});
}

@JS('URL.createObjectURL')
external String _createObjectUrl(_JsBlob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

@JS('window.open')
external _Janela? _windowOpen(String url, String target);

extension type _Janela._(JSObject _) implements JSObject {
  external set opener(JSAny? value);
  external set location(String url);
  external bool get closed;
  external void close();
}

@JS('document.createElement')
external _JsAnchorElement _createElement(String tagName);

@JS('document.body.appendChild')
external void _appendChild(_JsAnchorElement child);

extension type _JsAnchorElement._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
  external void remove();
}

String _criarBlobUrl(Uint8List bytes) {
  final blob = _JsBlob(
    <JSAny>[bytes.toJS].toJS,
    _JsBlobOptions(type: 'application/pdf'),
  );
  return _createObjectUrl(blob);
}

class PreviaPdf {
  PreviaPdf() {
    _aba = _windowOpen('about:blank', '_blank');
    _aba?.opener = null;
  }

  _Janela? _aba;

  Future<void> abrir(Uint8List bytes, String nome, Rect origem) async {
    final aba = _aba;
    if (aba == null) {
      await baixarPdfBytes(bytes, nome, shareOrigin: origem);
      return;
    }
    if (aba.closed) return;
    final url = _criarBlobUrl(bytes);
    try {
      aba.location = url;
      _aba = null;
    } finally {
      Future<void>.delayed(
        const Duration(seconds: 60),
        () => _revokeObjectUrl(url),
      );
    }
  }

  void fecharSeVazia() {
    final aba = _aba;
    if (aba != null && !aba.closed) aba.close();
  }
}

Future<bool> baixarPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  Rect? shareOrigin,
}) async {
  final url = _criarBlobUrl(bytes);
  final anchor = _createElement('a')
    ..href = url
    ..download = nomeArquivo;
  try {
    _appendChild(anchor);
    anchor.click();
  } finally {
    anchor.remove();
    Future<void>.delayed(
      const Duration(seconds: 60),
      () => _revokeObjectUrl(url),
    );
  }
  return true;
}

Future<void> compartilharPdfBytes(
  Uint8List bytes,
  String nomeArquivo, {
  String titulo = 'MTR EcoTech',
  Rect? shareOrigin,
}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        title: titulo,
        files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
        fileNameOverrides: [nomeArquivo],
        sharePositionOrigin: shareOrigin,
      ),
    );
  } catch (_) {
    await baixarPdfBytes(bytes, nomeArquivo, shareOrigin: shareOrigin);
  }
}
