import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services.dart';
import 'core/theme.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await AppServices.init();
  final mode = readMode(await services.db.get('theme_mode'));
  runApp(ProviderScope(overrides: [
    themeModeProvider.overrideWith((ref) => mode),
    servicesProvider.overrideWithValue(services)
  ], child: const EnglishakApp()));
}

class EnglishakApp extends ConsumerStatefulWidget {
  const EnglishakApp({super.key});
  @override
  ConsumerState<EnglishakApp> createState() => _EnglishakAppState();
}

class _EnglishakAppState extends ConsumerState<EnglishakApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _promo();
  }

  /// Launch-period check in the background; never blocks the (offline) app.
  Future<void> _promo() async {
    if (await ref.read(servicesProvider).checkPromo()) bumpRefresh(ref);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // clock guard: a backwards jump while the app was in the background is detected here
      ref.read(servicesProvider).license.observeClock().then((_) {
        bumpRefresh(ref);
        _promo();
      });
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'إنجليزك',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const HomeScreen(),
      );
}
