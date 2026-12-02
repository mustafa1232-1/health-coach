import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screen.dart';
import '../common/charts.dart';
import '../common/files.dart';
import '../common/options.dart';
import '../common/providers.dart';
import '../user/photos_screen.dart';
import '../user/progress_screen.dart';
import '../user/today_screen.dart' show exerciseName, exerciseDose;
import 'course_editor_screen.dart';
import 'report_pdf.dart';
import 'subscription_sheet.dart';

class UserDetailScreen extends ConsumerWidget {
  final String userId;
  const UserDetailScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(adminUserProvider(userId));
    return AsyncView<Json>(
      value: d,
      onRetry: () => ref.invalidate(adminUserProvider(userId)),
      builder: (data) => _Detail(data: data),
    );
  }
}

class _Detail extends ConsumerWidget {
  final Json data;
  const _Detail({required this.data});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = data['user'] as Json;
    final id = u['id'] as String;
    final status = u['status'] as String;
    final api = ref.read(apiProvider);
    void reload() {
      ref.invalidate(adminUserProvider(id));
      ref.invalidate(dashboardProvider);
    }

    Future<void> act(String path, String q) async {
      if (!await confirm(context, q)) return;
      if (!context.mounted) return;
      await runAction(context, () => api.post('/admin/users/$id/$path'), success: t('done_ok'));
      reload();
    }

    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: Text(u['name']),
          actions: [
            IconButton(icon: const Icon(Icons.chat_bubble_outline), tooltip: t('chat'), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(userId: id, title: u['name'])))),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'remind':
                    await showRemindDialog(context, ref, id);
                  case 'report':
                    await showReportPdf(context, ref, id);
                  case 'freeze':
                    await act('freeze', t('freeze_q'));
                  case 'unfreeze':
                    await act('unfreeze', t('unfreeze_q'));
                  case 'stop':
                    await act('stop', t('stop_q'));
                  case 'edit':
                    await showEditUserSheet(context, ref, u);
                    reload();
                  case 'delete':
                    if (await confirm(context, t('delete_user_q'), danger: true)) {
                      await api.delete('/admin/users/$id');
                      ref.invalidate(dashboardProvider);
                      if (context.mounted) Navigator.pop(context);
                    }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'remind', child: ListTile(leading: const Icon(Icons.notifications_active_outlined), title: Text(t('send_reminder')))),
                PopupMenuItem(value: 'report', child: ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(t('weekly_report_pdf')))),
                PopupMenuItem(value: 'edit', child: ListTile(leading: const Icon(Icons.edit_outlined), title: Text(t('edit_profile')))),
                if (status == 'ACTIVE') PopupMenuItem(value: 'freeze', child: ListTile(leading: const Icon(Icons.ac_unit), title: Text(t('freeze')))),
                if (status == 'FROZEN') PopupMenuItem(value: 'unfreeze', child: ListTile(leading: const Icon(Icons.play_arrow), title: Text(t('unfreeze')))),
                if (status == 'ACTIVE' || status == 'FROZEN') PopupMenuItem(value: 'stop', child: ListTile(leading: const Icon(Icons.stop_circle_outlined, color: badColor), title: Text(t('stop_subscription')))),
                PopupMenuItem(value: 'delete', child: ListTile(leading: const Icon(Icons.delete_outline, color: badColor), title: Text(t('delete_user')))),
              ],
            ),
          ],
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: t('overview')),
            Tab(text: t('daily_log')),
            Tab(text: t('tab_progress')),
            Tab(text: t('payments')),
            Tab(text: t('lab_tests')),
            Tab(text: t('coach_notes')),
          ]),
        ),
        body: TabBarView(children: [
          _Overview(data: data, onChanged: reload),
          _DayTab(userId: id),
          _ProgressTab(userId: id),
          _PaymentsTab(data: data, onChanged: reload),
          _LabsTab(userId: id),
          _NotesTab(data: data, onChanged: reload),
        ]),
      ),
    );
  }
}

Future<void> showRemindDialog(BuildContext context, WidgetRef ref, String userId) async {
  final c = TextEditingController();
  final presets = [t('remind_preset_meal'), t('remind_preset_workout'), t('remind_preset_water'), t('remind_preset_log')];
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(t('send_reminder')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(spacing: 6, runSpacing: 6, children: presets.map((p) => ActionChip(label: Text(p), onPressed: () => setS(() => c.text = p))).toList()),
          const SizedBox(height: 12),
          TextField(controller: c, maxLines: 3, decoration: InputDecoration(hintText: t('message'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('send'))),
        ],
      ),
    ),
  );
  if (ok == true && c.text.trim().isNotEmpty && context.mounted) {
    await runAction(context, () => ref.read(apiProvider).post('/admin/users/$userId/remind', {'message': c.text.trim()}), success: t('sent'));
  }
}

class _Overview extends ConsumerWidget {
  final Json data;
  final VoidCallback onChanged;
  const _Overview({required this.data, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = data['user'] as Json;
    final sub = data['subscription'] as Json?;
    final stats = data['stats'] as Json;
    final a7 = data['adherence7'] as Json;
    final a30 = data['adherence30'] as Json;
    final course = data['activeCourse'] as Json?;
    final status = u['status'];
    Widget info(String k, dynamic v) => (v == null || v.toString().isEmpty)
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 130, child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.outline))), Expanded(child: Text(v.toString()))]),
          );
    return ListView(padding: const EdgeInsets.all(16), children: [
      AppCard(
        child: Row(children: [
          Avatar(url: u['avatarUrl'], name: u['name'], radius: 30, online: u['online'] == true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u['name'], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              Text(u['phone'], textDirection: TextDirection.ltr),
              const SizedBox(height: 4),
              Row(children: [StatusChip(status), const SizedBox(width: 8), if (u['lastActiveAt'] != null) Flexible(child: Text('${t('last_seen')} ${fmtDateTime(u['lastActiveAt'], currentLocale)}', style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis))]),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      if (['PENDING', 'REJECTED', 'EXPIRED', 'STOPPED'].contains(status))
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              onPressed: () async {
                if (await showSubscriptionSheet(context, ref, u['id'], renew: false)) onChanged();
              },
              label: Text(t('activate_account')),
            ),
          ),
          if (status == 'PENDING') ...[
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                if (await confirm(context, t('reject_q'), danger: true) && context.mounted) {
                  await runAction(context, () => ref.read(apiProvider).post('/admin/users/${u['id']}/reject'));
                  onChanged();
                }
              },
              child: Text(t('reject')),
            ),
          ],
        ]),
      if (sub != null)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.card_membership, color: brand),
              const SizedBox(width: 8),
              Expanded(child: Text('${sub['months']} ${t('months')} · ${money(sub['finalPrice'])}', style: const TextStyle(fontWeight: FontWeight.w700))),
              StatusChip(sub['status']),
            ]),
            const SizedBox(height: 6),
            Text('${fmtDate(sub['startDate'], currentLocale)} → ${fmtDate(sub['endDate'], currentLocale)} · ${t('days_left')}: ${sub['daysLeft']}'),
            if (sub['discountType'] != 'NONE') Text('${t('discount')}: ${sub['discountType'] == 'PERCENT' ? '${sub['discountValue']}%' : money(sub['discountValue'])}', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(children: [
              FilledButton.tonalIcon(
                onPressed: () async {
                  if (await showSubscriptionSheet(context, ref, u['id'], renew: true)) onChanged();
                },
                icon: const Icon(Icons.autorenew),
                label: Text(t('renew')),
              ),
            ]),
          ]),
        ),
      const SizedBox(height: 12),
      StatGrid(children: [
        StatTile(label: t('commitment_7d'), value: a7['score'] == null ? '-' : '${a7['score']}%', icon: Icons.track_changes, color: scoreColor(a7['score'])),
        StatTile(label: t('commitment_30d'), value: a30['score'] == null ? '-' : '${a30['score']}%', icon: Icons.calendar_month, color: scoreColor(a30['score'])),
        StatTile(label: t('meals_on_time'), value: a7['mealsOnTimePct'] == null ? '-' : '${a7['mealsOnTimePct']}%', icon: Icons.restaurant, sub: '${t('meals_late')}: ${a7['mealsLatePct'] ?? '-'}%'),
        StatTile(label: t('workouts_done'), value: a7['exerciseCompletionPct'] == null ? '-' : '${a7['exerciseCompletionPct']}%', icon: Icons.fitness_center),
        StatTile(label: t('avg_calories'), value: a7['avgCalories'] == null ? '-' : '${a7['avgCalories']}', icon: Icons.local_fire_department_outlined, sub: 'kcal'),
        StatTile(label: t('avg_water'), value: a7['avgWaterMl'] == null ? '-' : '${a7['avgWaterMl']}', icon: Icons.water_drop_outlined, sub: 'ml'),
        StatTile(label: t('current_weight'), value: '${numFmt(stats['currentWeightKg'], digits: 1)} kg', icon: Icons.monitor_weight_outlined, sub: stats['weightChange'] == null ? null : '${(stats['weightChange'] as num) > 0 ? '+' : ''}${stats['weightChange']} kg'),
        StatTile(label: 'BMI', value: '${stats['bmi'] ?? '-'}', icon: Icons.accessibility_new, sub: stats['calories'] == null ? null : '${t('tdee')} ${stats['calories']['tdee']} kcal'),
      ]),
      SectionTitle(t('last_7_days')),
      AppCard(
        child: SimpleBarChart(
          bars: (a7['days'] as List).map((d) => (d['date'] as String, ((d['score'] ?? 0) as num).toDouble())).toList(),
          height: 140,
          fmt: (v) => '${v.round()}%',
        ),
      ),
      SectionTitle(t('program'), trailing: TextButton.icon(
        icon: Icon(course == null ? Icons.add : Icons.edit_outlined),
        label: Text(course == null ? t('create_course') : t('edit')),
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseEditorScreen(courseId: course?['id'], userId: u['id'], userName: u['name'])));
          onChanged();
        },
      )),
      AppCard(child: Text(course == null ? t('no_course_for_user') : course['title'])),
      SectionTitle(t('health_profile')),
      AppCard(
        child: Column(children: [
          info(t('address'), u['address']),
          info(t('gender'), u['gender'] == null ? null : t(u['gender'] == 'MALE' ? 'male' : 'female')),
          info(t('age'), stats['age']),
          info(t('height'), u['heightCm'] == null ? null : '${u['heightCm']} cm'),
          info(t('start_weight'), u['initialWeightKg'] == null ? null : '${u['initialWeightKg']} kg'),
          info(t('target_weight'), u['targetWeightKg'] == null ? null : '${u['targetWeightKg']} kg'),
          info(t('goal'), u['goal'] == null ? null : t('goal_${u['goal']}')),
          info(t('activity_level'), u['activityLevel'] == null ? null : t('activity_${u['activityLevel']}')),
          info(t('health_conditions'), u['healthConditions']),
          info(t('allergies'), u['allergies']),
          info(t('medications'), u['medications']),
          info(t('injuries'), u['injuries']),
          info(t('notes_for_coach'), u['notes']),
          info(t('joined'), fmtDate(u['createdAt'], currentLocale)),
        ]),
      ),
    ]);
  }
}

/// Admin view of one day: what was planned vs what was logged.
class _DayTab extends ConsumerStatefulWidget {
  final String userId;
  const _DayTab({required this.userId});
  @override
  ConsumerState<_DayTab> createState() => _DayTabState();
}

class _DayTabState extends ConsumerState<_DayTab> {
  String date = today();
  @override
  Widget build(BuildContext context) {
    final f = ref.watch(_dayProvider((widget.userId, date)));
    return Column(children: [
      Row(children: [
        IconButton(onPressed: () => setState(() => date = ymd(DateTime.parse(date).subtract(const Duration(days: 1)))), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Center(child: Text(date == today() ? t('today') : fmtDate(date, currentLocale), style: const TextStyle(fontWeight: FontWeight.w700)))),
        IconButton(onPressed: date == today() ? null : () => setState(() => date = ymd(DateTime.parse(date).add(const Duration(days: 1)))), icon: const Icon(Icons.chevron_right)),
      ]),
      Expanded(
        child: AsyncView<Json>(
          value: f,
          builder: (d) {
            if (d['course'] == null) return EmptyState(icon: Icons.event_busy, text: t('no_course_for_user'));
            final meals = (d['meals'] as List).cast<Json>();
            final ex = (d['exercises'] as List).cast<Json>();
            final totals = d['totals'] as Json;
            final target = d['course']['dailyCalorieTarget'];
            return ListView(padding: const EdgeInsets.all(16), children: [
              StatGrid(children: [
                StatTile(label: t('calories'), value: '${totals['calories']}', sub: target == null ? 'kcal' : '/ $target kcal', icon: Icons.local_fire_department_outlined, color: target != null && totals['calories'] > target * 1.1 ? badColor : okColor),
                StatTile(label: t('water'), value: '${d['water']['totalMl']}', sub: ltr('/ ${d['water']['targetMl']} ml'), icon: Icons.water_drop_outlined, color: infoColor),
                StatTile(label: t('sleep'), value: d['sleepLog'] == null ? '-' : '${(d['sleepLog']['durationMin'] / 60).toStringAsFixed(1)} h', icon: Icons.bedtime_outlined, color: Colors.indigo),
                StatTile(label: t('mood_energy'), value: d['mood'] == null ? '-' : '${d['mood']['mood']}/5 · ${d['mood']['energy']}/5', icon: Icons.mood),
              ]),
              SectionTitle(t('meals')),
              ...meals.map((m) {
                final log = m['log'] as Json?;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(fmtHm(m['time'], currentLocale), style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(m['name'], style: const TextStyle(fontWeight: FontWeight.w700))),
                        log == null ? Text(t('not_logged'), style: const TextStyle(color: badColor, fontWeight: FontWeight.w700)) : StatusChip(log['status']),
                      ]),
                      if (log != null) ...[
                        Text('${t('logged_at')} ${fmtTime(log['loggedAt'], currentLocale)} · ${numFmt(log['totalCalories'])} kcal'),
                        ...(log['items'] as List).map((i) => Text('• ${i['name']} × ${numFmt(i['quantity'], digits: (i['quantity'] as num) % 1 == 0 ? 0 : 1)} (${numFmt(i['calories'])} kcal)', style: Theme.of(context).textTheme.bodySmall)),
                        if ((log['note'] ?? '').toString().isNotEmpty) Text('📝 ${log['note']}', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ]),
                  ),
                );
              }),
              if ((d['extraMeals'] as List).isNotEmpty) ...[
                SectionTitle(t('extra_food')),
                ...(d['extraMeals'] as List).map((l) => Text('• ${(l['items'] as List).map((i) => i['name']).join('، ')} — ${numFmt(l['totalCalories'])} kcal')),
              ],
              SectionTitle(t('workouts')),
              ...ex.map((e) => ListTile(
                    leading: Icon(e['log']?['completed'] == true ? Icons.check_circle : Icons.cancel_outlined, color: e['log']?['completed'] == true ? okColor : badColor),
                    title: Text(exerciseName(e['exercise'])),
                    subtitle: Text(exerciseDose(e)),
                    trailing: e['log'] == null ? null : StatusChip(e['log']['status']),
                  )),
            ]);
          },
        ),
      ),
    ]);
  }
}

final _dayProvider = FutureProvider.autoDispose.family<Json, (String, String)>((ref, k) async => await ref.read(apiProvider).get('/admin/users/${k.$1}/day', query: {'date': k.$2}) as Json);
final _progressProvider = FutureProvider.autoDispose.family<Json, String>((ref, id) async {
  final api = ref.read(apiProvider);
  final r = await Future.wait([api.get('/admin/users/$id/progress', query: {'days': 90}), api.get('/admin/users/$id/adherence', query: {'from': ymd(DateTime.now().subtract(const Duration(days: 29))), 'to': today()})]);
  final user = (await api.get('/admin/users/$id'))['user'] as Json;
  final m = (r[0]['measurements'] as List).where((x) => x['weightKg'] != null).toList();
  final start = user['initialWeightKg'] ?? (m.isEmpty ? null : m.first['weightKg']);
  final cur = m.isEmpty ? start : m.last['weightKg'];
  return {
    ...(r[0] as Json),
    'adherence': r[1],
    'weight': {'start': start, 'current': cur, 'target': user['targetWeightKg'], 'change': start != null && cur != null ? ((cur - start) * 10).round() / 10 : null},
  };
});

class _ProgressTab extends ConsumerWidget {
  final String userId;
  const _ProgressTab({required this.userId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(_progressProvider(userId));
    return AsyncView<Json>(
      value: p,
      builder: (d) => ListView(padding: const EdgeInsets.all(16), children: [
        if ((d['photos'] as List).isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PhotosScreen(photos: d['photos']))),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text('${t('progress_photos')} (${(d['photos'] as List).length})'),
          ),
        const SizedBox(height: 8),
        ProgressBody(data: d),
      ]),
    );
  }
}

class _PaymentsTab extends ConsumerWidget {
  final Json data;
  final VoidCallback onChanged;
  const _PaymentsTab({required this.data, required this.onChanged});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subs = (data['subscriptions'] as List).cast<Json>();
    final pays = (data['payments'] as List).cast<Json>();
    final id = data['user']['id'];
    return ListView(padding: const EdgeInsets.all(16), children: [
      StatGrid(children: [
        StatTile(label: t('total_paid'), value: money(data['totalPaid']), icon: Icons.payments_outlined, color: okColor),
        StatTile(label: t('subscriptions'), value: '${subs.length}', icon: Icons.card_membership),
      ]),
      SectionTitle(t('payments'), trailing: TextButton.icon(
        onPressed: () async {
          if (await showAddPaymentDialog(context, ref, id)) onChanged();
        },
        icon: const Icon(Icons.add),
        label: Text(t('add_payment')),
      )),
      ...pays.map((p) => ListTile(
            leading: const CircleAvatar(child: Icon(Icons.receipt_long, size: 20)),
            title: Text(money(p['amount'])),
            subtitle: Text('${fmtDate(p['paidAt'], currentLocale)} · ${t('pm_${p['method']}')}${(p['note'] ?? '').toString().isNotEmpty ? ' · ${p['note']}' : ''}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, t('delete_payment_q'), danger: true)) {
                  await ref.read(apiProvider).delete('/admin/payments/${p['id']}');
                  onChanged();
                }
              },
            ),
          )),
      SectionTitle(t('subscription_history')),
      ...subs.map((s) => ListTile(
            leading: const Icon(Icons.card_membership),
            title: Text('${s['months']} ${t('months')} · ${money(s['finalPrice'])}${s['isRenewal'] == true ? ' · ${t('renewal')}' : ''}'),
            subtitle: Text('${fmtDate(s['startDate'], currentLocale)} → ${fmtDate(s['endDate'], currentLocale)}${s['frozenDays'] > 0 ? ' · ${t('frozen_days')} ${s['frozenDays']}' : ''}'),
            trailing: StatusChip(s['status']),
          )),
    ]);
  }
}

Future<bool> showAddPaymentDialog(BuildContext context, WidgetRef ref, String userId) async {
  final amount = TextEditingController();
  final note = TextEditingController();
  String method = 'cash';
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: Text(t('add_payment')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('amount'), suffixText: 'IQD')),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: method,
            decoration: InputDecoration(labelText: t('payment_method')),
            items: paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(t('pm_$m')))).toList(),
            onChanged: (v) => setS(() => method = v!),
          ),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: InputDecoration(labelText: t('note_optional'))),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('save')))],
      ),
    ),
  );
  if (ok != true || !context.mounted) return false;
  final a = int.tryParse(amount.text.replaceAll(',', ''));
  if (a == null || a <= 0) return false;
  final r = await runAction(context, () => ref.read(apiProvider).post('/admin/payments', {'userId': userId, 'amount': a, 'method': method, 'note': note.text.trim()}), success: t('saved'));
  return r != null;
}

final _labsProvider = FutureProvider.autoDispose.family<List, String>((ref, id) async => (await ref.read(apiProvider).get('/admin/lab-tests', query: {'userId': id}))['items'] as List);

class _LabsTab extends ConsumerWidget {
  final String userId;
  const _LabsTab({required this.userId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labs = ref.watch(_labsProvider(userId));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await showRequestLabsSheet(context, ref, userId)) ref.invalidate(_labsProvider(userId));
        },
        icon: const Icon(Icons.add),
        label: Text(t('request_tests')),
      ),
      body: AsyncView<List>(
        value: labs,
        builder: (items) => items.isEmpty
            ? EmptyState(icon: Icons.biotech_outlined, text: t('no_lab_tests'))
            : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: items.map((l) => Padding(padding: const EdgeInsets.only(bottom: 10), child: LabAdminCard(test: l, onChanged: () => ref.invalidate(_labsProvider(userId))))).toList()),
      ),
    );
  }
}

class LabAdminCard extends ConsumerWidget {
  final Json test;
  final VoidCallback onChanged;
  final bool showUser;
  const LabAdminCard({super.key, required this.test, required this.onChanged, this.showUser = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = (test['files'] as List).cast<Json>();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(showUser ? '${test['name']} · ${test['user']['name']}' : test['name'], style: const TextStyle(fontWeight: FontWeight.w700))),
          StatusChip(test['status']),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: () async {
              if (await confirm(context, t('delete_q'), danger: true)) {
                await ref.read(apiProvider).delete('/admin/lab-tests/${test['id']}');
                onChanged();
              }
            },
          ),
        ]),
        Text('${t('requested_on')} ${fmtDate(test['requestedAt'], currentLocale)}${test['uploadedAt'] != null ? ' · ${t('uploaded_on')} ${fmtDate(test['uploadedAt'], currentLocale)}' : ''}', style: Theme.of(context).textTheme.bodySmall),
        if (files.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: files.map((f) => f['fileType'] == 'image' ? GestureDetector(onTap: () => openImage(context, f['url']), child: NetImage(f['url'], height: 80, width: 80, radius: BorderRadius.circular(8))) : ActionChip(avatar: Icon(fileIcon(f['fileType']), size: 18), label: Text(f['fileName'] ?? t('file')), onPressed: () => openRemoteFile(context, ref, f['url'], f['fileType']))).toList()),
        ],
        if ((test['adminComment'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('coach_comment')}: ${test['adminComment']}')),
        if (test['status'] == 'UPLOADED')
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonal(
              onPressed: () async {
                final c = TextEditingController();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(t('review_result')),
                    content: TextField(controller: c, maxLines: 3, decoration: InputDecoration(hintText: t('comment_for_user'))),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('mark_reviewed')))],
                  ),
                );
                if (ok == true && context.mounted) {
                  await runAction(context, () => ref.read(apiProvider).patch('/admin/lab-tests/${test['id']}', {'status': 'REVIEWED', 'adminComment': c.text.trim()}));
                  onChanged();
                }
              },
              child: Text(t('review_result')),
            ),
          ),
      ]),
    );
  }
}

Future<bool> showRequestLabsSheet(BuildContext context, WidgetRef ref, String userId) async {
  final r = await showAppSheet<bool>(context, title: t('request_tests'), builder: (c) => _RequestLabsForm(userId: userId));
  return r == true;
}

class _RequestLabsForm extends ConsumerStatefulWidget {
  final String userId;
  const _RequestLabsForm({required this.userId});
  @override
  ConsumerState<_RequestLabsForm> createState() => _RequestLabsFormState();
}

class _RequestLabsFormState extends ConsumerState<_RequestLabsForm> {
  final tests = <(TextEditingController, TextEditingController)>[(TextEditingController(), TextEditingController())];
  static const common = ['CBC', 'Vitamin D', 'Vitamin B12', 'HbA1c', 'Lipid profile', 'TSH', 'Ferritin', 'Liver function', 'Kidney function'];

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: common
            .map((n) => ActionChip(
                  label: Text(n),
                  onPressed: () => setState(() {
                    final empty = tests.where((x) => x.$1.text.isEmpty);
                    if (empty.isNotEmpty) {
                      empty.first.$1.text = n;
                    } else {
                      tests.add((TextEditingController(text: n), TextEditingController()));
                    }
                  }),
                ))
            .toList(),
      ),
      const SizedBox(height: 12),
      ...tests.asMap().entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(child: Column(children: [
                TextField(controller: e.value.$1, decoration: InputDecoration(labelText: '${t('test_name')} ${e.key + 1}')),
                const SizedBox(height: 4),
                TextField(controller: e.value.$2, decoration: InputDecoration(labelText: t('note_optional'), isDense: true)),
              ])),
              if (tests.length > 1) IconButton(onPressed: () => setState(() => tests.removeAt(e.key)), icon: const Icon(Icons.close)),
            ]),
          )),
      TextButton.icon(onPressed: () => setState(() => tests.add((TextEditingController(), TextEditingController()))), icon: const Icon(Icons.add), label: Text(t('add_test'))),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () async {
          final list = tests.where((x) => x.$1.text.trim().isNotEmpty).map((x) => {'name': x.$1.text.trim(), 'notes': x.$2.text.trim()}).toList();
          if (list.isEmpty) return;
          final r = await runAction(context, () => ref.read(apiProvider).post('/admin/lab-tests', {'userId': widget.userId, 'tests': list}), success: t('sent'));
          if (r != null && context.mounted) Navigator.pop(context, true);
        },
        child: Text(t('send_request')),
      ),
    ]);
  }
}

class _NotesTab extends ConsumerWidget {
  final Json data;
  final VoidCallback onChanged;
  const _NotesTab({required this.data, required this.onChanged});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = (data['notes'] as List).cast<Json>();
    final id = data['user']['id'];
    final c = TextEditingController();
    return Column(children: [
      Expanded(
        child: notes.isEmpty
            ? EmptyState(icon: Icons.sticky_note_2_outlined, text: t('private_notes_hint'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: notes
                    .map((n) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            color: n['pinned'] == true ? Colors.amber.withValues(alpha: .15) : null,
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n['text']), const SizedBox(height: 4), Text(fmtDateTime(n['createdAt'], currentLocale), style: Theme.of(context).textTheme.bodySmall)])),
                              IconButton(
                                icon: Icon(n['pinned'] == true ? Icons.push_pin : Icons.push_pin_outlined, size: 20),
                                onPressed: () async {
                                  await ref.read(apiProvider).patch('/admin/users/$id/notes/${n['id']}', {'pinned': n['pinned'] != true});
                                  onChanged();
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 20),
                                onPressed: () async {
                                  await ref.read(apiProvider).delete('/admin/users/$id/notes/${n['id']}');
                                  onChanged();
                                },
                              ),
                            ]),
                          ),
                        ))
                    .toList(),
              ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: TextField(controller: c, minLines: 1, maxLines: 4, decoration: InputDecoration(hintText: t('add_private_note')))),
            const SizedBox(width: 6),
            IconButton.filled(
              onPressed: () async {
                if (c.text.trim().isEmpty) return;
                await runAction(context, () => ref.read(apiProvider).post('/admin/users/$id/notes', {'text': c.text.trim()}));
                onChanged();
              },
              icon: const Icon(Icons.send),
            ),
          ]),
        ),
      ),
    ]);
  }
}

Future<void> showEditUserSheet(BuildContext context, WidgetRef ref, Json u) async {
  final keys = ['name', 'phone', 'address', 'heightCm', 'initialWeightKg', 'targetWeightKg', 'healthConditions', 'allergies', 'medications', 'injuries', 'notes'];
  final c = {for (final k in keys) k: TextEditingController(text: (u[k] ?? '').toString())};
  const numeric = {'heightCm', 'initialWeightKg', 'targetWeightKg'};
  final labels = {'name': 'full_name', 'phone': 'phone', 'address': 'address', 'heightCm': 'height', 'initialWeightKg': 'start_weight', 'targetWeightKg': 'target_weight', 'healthConditions': 'health_conditions', 'allergies': 'allergies', 'medications': 'medications', 'injuries': 'injuries', 'notes': 'notes_for_coach'};
  await showAppSheet(
    context,
    title: t('edit_profile'),
    builder: (ctx) => ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      ...keys.map((k) => Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: c[k], keyboardType: numeric.contains(k) ? TextInputType.number : null, decoration: InputDecoration(labelText: t(labels[k]!))))),
      FilledButton(
        onPressed: () async {
          final body = <String, dynamic>{for (final k in keys) k: numeric.contains(k) ? num.tryParse(c[k]!.text) : c[k]!.text.trim()};
          final r = await runAction(ctx, () => ref.read(apiProvider).patch('/admin/users/${u['id']}', body), success: t('saved'));
          if (r != null && ctx.mounted) Navigator.pop(ctx);
        },
        child: Text(t('save')),
      ),
    ]),
  );
}
