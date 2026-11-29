import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/notifications_screen.dart';
import '../common/providers.dart';
import '../common/settings_tiles.dart';
import 'labs_screen.dart';
import 'photos_screen.dart';
import 'profile_screen.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    final labs = ref.watch(labTestsProvider).value ?? [];
    final pendingLabs = labs.where((l) => l['status'] == 'REQUESTED').length;
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_more'))),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(meProvider.future),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AsyncView<Json>(
            value: me,
            onRetry: () => ref.invalidate(meProvider),
            builder: (d) {
              final u = d['user'] as Json;
              final sub = d['subscription'] as Json?;
              final stats = d['stats'] as Json;
              final left = (sub?['daysLeft'] as num?)?.toInt();
              final totalDays = sub == null ? 1 : DateTime.parse(sub['endDate']).difference(DateTime.parse(sub['startDate'])).inDays.clamp(1, 100000);
              return Column(children: [
                AppCard(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
                  child: Row(children: [
                    Avatar(url: u['avatarUrl'], name: u['name'], radius: 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u['name'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        Text(u['phone'], textDirection: TextDirection.ltr),
                        Text('BMI ${stats['bmi'] ?? '-'} · ${numFmt(stats['currentWeightKg'], digits: 1)} kg', style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                    const Icon(Icons.chevron_right),
                  ]),
                ),
                const SizedBox(height: 12),
                if (sub != null)
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.card_membership, color: brand),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${t('subscription')} · ${sub['months']} ${t('months')}', style: const TextStyle(fontWeight: FontWeight.w700))),
                        StatusChip(sub['status']),
                      ]),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(value: left == null ? 0 : (1 - left / totalDays).clamp(0, 1), minHeight: 8, borderRadius: BorderRadius.circular(8), color: (left ?? 0) <= 7 ? warnColor : brand),
                      const SizedBox(height: 8),
                      Text('${t('days_left')}: ${left ?? '-'} · ${t('ends_on')} ${fmtDate(sub['endDate'], currentLocale)}'),
                      if (stats['calories'] != null) Text('${t('suggested_calories')}: ${stats['calories']['tdee']} kcal', style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.biotech_outlined),
                title: Text(t('lab_tests')),
                trailing: pendingLabs > 0 ? Badge(label: Text('$pendingLabs')) : const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LabsScreen())),
              ),
              ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(t('progress_photos')), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PhotosScreen()))),
              ListTile(leading: const Icon(Icons.notifications_none), title: Text(t('notifications')), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
              ListTile(leading: const Icon(Icons.person_outline), title: Text(t('edit_profile')), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()))),
            ]),
          ),
          const SizedBox(height: 12),
          const AppCard(padding: EdgeInsets.zero, child: SettingsTiles()),
        ]),
      ),
    );
  }
}
