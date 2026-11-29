import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/push.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Language, theme and logout tiles shared by user and admin.
class SettingsTiles extends ConsumerWidget {
  const SettingsTiles({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(prefsProvider);
    return Column(children: [
      ListTile(
        leading: const Icon(Icons.language),
        title: Text(t('language')),
        trailing: SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'ar', label: Text('ع')), ButtonSegment(value: 'en', label: Text('EN'))],
          selected: {p.locale},
          onSelectionChanged: (s) async {
            await ref.read(prefsProvider.notifier).setLocale(s.first);
            try {
              await ref.read(apiProvider).patch('/me', {'locale': s.first});
            } catch (_) {}
          },
        ),
      ),
      ListTile(
        leading: const Icon(Icons.dark_mode_outlined),
        title: Text(t('theme')),
        trailing: DropdownButton<ThemeMode>(
          value: p.themeMode,
          underline: const SizedBox.shrink(),
          items: [
            DropdownMenuItem(value: ThemeMode.system, child: Text(t('theme_system'))),
            DropdownMenuItem(value: ThemeMode.light, child: Text(t('theme_light'))),
            DropdownMenuItem(value: ThemeMode.dark, child: Text(t('theme_dark'))),
          ],
          onChanged: (m) => ref.read(prefsProvider.notifier).setTheme(m!),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.logout, color: badColor),
        title: Text(t('logout'), style: const TextStyle(color: badColor)),
        onTap: () async {
          if (!await confirm(context, t('logout_q'))) return;
          await Push.unregister(ref.read(apiProvider));
          await ref.read(sessionProvider.notifier).logout();
        },
      ),
    ]);
  }
}
