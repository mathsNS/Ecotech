import 'dart:async';
import 'dart:typed_data';

import 'package:ecotech_mobile/core/api/api_exception.dart';
import 'package:ecotech_mobile/core/utils/pdf_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MTR e CDF aceitam IDs curtos e mantêm o padrão do servidor', () {
    expect(nomePdf('MTR', 'abc'), 'MTR-ABC.pdf');
    expect(nomePdf('CDF', 'a0123456789'), 'CDF-A0123456.pdf');
  });

  testWidgets('recusa resposta sem cabeçalho PDF antes do compartilhamento', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Placeholder()));
    final context = tester.element(find.byType(Placeholder));
    await expectLater(
      executarAcaoPdf(
        context,
        'compartilhar',
        'arquivo.pdf',
        () async => Uint8List.fromList('<html>'.codeUnits),
      ),
      throwsA(isA<ApiException>()),
    );
  });

  testWidgets('ignora PDF que chega depois de sair da tela', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Placeholder()));
    final context = tester.element(find.byType(Placeholder));
    final dados = Completer<Uint8List>();
    final previa = executarAcaoPdf(
      context,
      'visualizar',
      'a.pdf',
      () => dados.future,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    dados.complete(Uint8List.fromList('%PDF-1.7'.codeUnits));
    await previa;
    expect(tester.takeException(), isNull);
  });
}
