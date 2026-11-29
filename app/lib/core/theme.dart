import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const brand = Color(0xFF12A37F);

ThemeData buildTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  return base.copyWith(
    scaffoldBackgroundColor: b == Brightness.light ? const Color(0xFFF5F7F6) : scheme.surface,
    appBarTheme: AppBarTheme(centerTitle: true, backgroundColor: b == Brightness.light ? const Color(0xFFF5F7F6) : scheme.surface, surfaceTintColor: Colors.transparent),
    cardTheme: CardThemeData(elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), color: b == Brightness.light ? Colors.white : scheme.surfaceContainerHigh),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: b == Brightness.light ? Colors.white : scheme.surfaceContainerHighest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outlineVariant)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
  );
}

class Prefs {
  final ThemeMode themeMode;
  final String locale;
  const Prefs(this.themeMode, this.locale);
}

class PrefsNotifier extends Notifier<Prefs> {
  @override
  Prefs build() => const Prefs(ThemeMode.system, 'ar');

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    state = Prefs(ThemeMode.values[p.getInt('themeMode') ?? 0], p.getString('locale') ?? 'ar');
  }

  Future<void> setTheme(ThemeMode m) async {
    state = Prefs(m, state.locale);
    (await SharedPreferences.getInstance()).setInt('themeMode', m.index);
  }

  Future<void> setLocale(String l) async {
    state = Prefs(state.themeMode, l);
    (await SharedPreferences.getInstance()).setString('locale', l);
  }
}

final prefsProvider = NotifierProvider<PrefsNotifier, Prefs>(PrefsNotifier.new);

/// Status colors
const okColor = Color(0xFF12A37F);
const warnColor = Color(0xFFF59E0B);
const badColor = Color(0xFFE5484D);
const infoColor = Color(0xFF3B82F6);

Color scoreColor(num? s) => s == null ? Colors.grey : (s >= 80 ? okColor : s >= 50 ? warnColor : badColor);
