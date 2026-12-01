import 'dart:io';

import 'package:ecotech_mobile/core/api/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ApiConfig valida URL base corretamente', () {
    expect(ApiConfig.baseUrl, isNotEmpty);
    expect(() => ApiConfig.validate(), returnsNormally);
  });

  test('AndroidManifest principal declara permissao INTERNET e build.gradle suporta assinatura externa', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(
      manifest,
      contains('android.permission.INTERNET'),
    );

    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('key.properties'));
    expect(gradle, contains('ECOTECH_KEYSTORE_PATH'));
    expect(gradle, contains('create("release")'));
  });

  test('Info.plist iOS declara descricoes de camera, fotos e localizacao', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('NSPhotoLibraryUsageDescription'));
    expect(plist, contains('NSCameraUsageDescription'));
    expect(plist, contains('NSLocationWhenInUseUsageDescription'));
  });
}
