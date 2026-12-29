import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api/api_config.dart';
import 'core/observability/app_observability.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ApiConfig.validate();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/Lato-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(['Lato'], license);
    final jakartaLicense = await rootBundle.loadString(
      'assets/fonts/PlusJakartaSans-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(['PlusJakartaSans'], jakartaLicense);
  });
  await AppObservability.runGuarded(
    () => runApp(const ProviderScope(child: EcoTechApp())),
  );
}

class EcoTechApp extends ConsumerWidget {
  const EcoTechApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'EcoTech',
      debugShowCheckedModeBanner: false,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
