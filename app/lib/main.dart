import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'core/i18n.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'features/root_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  final container = ProviderContainer();
  await container.read(prefsProvider.notifier).load();
  await container.read(sessionProvider.notifier).init();
  Push.init();
  runApp(UncontrolledProviderScope(container: container, child: const CoachApp()));
}

class CoachApp extends ConsumerWidget {
  const CoachApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    currentLocale = prefs.locale;
    return MaterialApp(
      title: t('app_name'),
      debugShowCheckedModeBanner: false,
      locale: Locale(prefs.locale),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: prefs.themeMode,
      home: const RootGate(),
    );
  }
}
