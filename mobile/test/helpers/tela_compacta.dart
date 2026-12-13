import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> carregarFonteDoApp() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fonte = FontLoader('PlusJakartaSans');
  for (final peso in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    fonte.addFont(rootBundle.load('assets/fonts/PlusJakartaSans-$peso.ttf'));
  }
  await fonte.load();
}

void configurarTelaCompacta(WidgetTester tester, double escala) {
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
