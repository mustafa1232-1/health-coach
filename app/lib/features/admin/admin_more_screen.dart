import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../common/settings_tiles.dart';
import 'admin_tools.dart';
import 'library_screens.dart';
import 'payments_screen.dart';

class AdminMoreScreen extends ConsumerWidget {
  const AdminMoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(sessionProvider).user ?? {};
    void go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    Widget tile(IconData i, String k, Widget w) => ListTile(leading: Icon(i), title: Text(t(k)), trailing: const Icon(Icons.chevron_right), onTap: () => go(w));
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_more'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(child: Row(children: [Avatar(name: u['name'] ?? '', radius: 26), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(u['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w800)), Text(t('super_admin'))]))])),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            tile(Icons.payments_outlined, 'payments_revenue', const PaymentsScreen()),
            tile(Icons.price_change_outlined, 'price_plans', const PricePlansScreen()),
            tile(Icons.biotech_outlined, 'lab_tests', const AllLabsScreen()),
            tile(Icons.campaign_outlined, 'broadcast', const BroadcastScreen()),
            tile(Icons.summarize_outlined, 'weekly_reports', const WeeklyReportsScreen()),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            tile(Icons.restaurant_menu, 'food_library', const FoodsScreen()),
            tile(Icons.fitness_center, 'exercise_library', const ExercisesScreen()),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.password),
              title: Text(t('change_password')),
              onTap: () async {
                final c = TextEditingController();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text(t('change_password')),
                    content: TextField(controller: c, obscureText: true, decoration: InputDecoration(labelText: t('new_password'))),
                    actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save')))],
                  ),
                );
                if (ok == true && c.text.length >= 6 && context.mounted) {
                  await runAction(context, () => ref.read(apiProvider).patch('/me', {'password': c.text}), success: t('saved'));
                } else if (ok == true && context.mounted) {
                  toast(context, t('password_min'), error: true);
                }
              },
            ),
            const SettingsTiles(),
          ]),
        ),
      ]),
    );
  }
}
