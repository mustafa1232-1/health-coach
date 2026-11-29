import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/providers.dart';
import 'dashboard_screen.dart' show openUser;
import 'report_pdf.dart';
import 'user_detail_screen.dart' show LabAdminCard, showRequestLabsSheet;
import 'user_picker.dart';

// ================= Price plans =================
class PricePlansScreen extends ConsumerStatefulWidget {
  const PricePlansScreen({super.key});
  @override
  ConsumerState<PricePlansScreen> createState() => _PricePlansScreenState();
}

class _PricePlansScreenState extends ConsumerState<PricePlansScreen> {
  List<(TextEditingController, TextEditingController, bool)>? rows;

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(pricePlansProvider);
    if (rows == null && plans.hasValue) {
      rows = plans.value!.map((p) => (TextEditingController(text: '${p['months']}'), TextEditingController(text: '${p['price']}'), p['isActive'] == true)).toList();
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('price_plans')), actions: [
        TextButton(
          onPressed: () async {
            final body = rows!.where((r) => int.tryParse(r.$1.text) != null && int.tryParse(r.$2.text) != null).map((r) => {'months': int.parse(r.$1.text), 'price': int.parse(r.$2.text), 'isActive': r.$3}).toList();
            await runAction(context, () => ref.read(apiProvider).put('/admin/price-plans', body), success: t('saved'));
            ref.invalidate(pricePlansProvider);
          },
          child: Text(t('save')),
        ),
      ]),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(t('price_plans_hint'), style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              ...rows!.asMap().entries.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Expanded(child: TextField(controller: e.value.$1, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('months_count')))),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: TextField(controller: e.value.$2, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('price'), suffixText: 'IQD'))),
                      Switch(value: e.value.$3, onChanged: (v) => setState(() => rows![e.key] = (e.value.$1, e.value.$2, v))),
                      IconButton(onPressed: () => setState(() => rows!.removeAt(e.key)), icon: const Icon(Icons.delete_outline)),
                    ]),
                  )),
              TextButton.icon(onPressed: () => setState(() => rows!.add((TextEditingController(), TextEditingController(), true))), icon: const Icon(Icons.add), label: Text(t('add_plan'))),
            ]),
    );
  }
}

// ================= All lab tests =================
final _allLabsProvider = FutureProvider.autoDispose.family<List, String>((ref, status) async => (await ref.read(apiProvider).get('/admin/lab-tests', query: {'status': status}))['items'] as List);

class AllLabsScreen extends ConsumerStatefulWidget {
  const AllLabsScreen({super.key});
  @override
  ConsumerState<AllLabsScreen> createState() => _AllLabsScreenState();
}

class _AllLabsScreenState extends ConsumerState<AllLabsScreen> {
  String status = 'UPLOADED';
  @override
  Widget build(BuildContext context) {
    final labs = ref.watch(_allLabsProvider(status));
    return Scaffold(
      appBar: AppBar(title: Text(t('lab_tests'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final u = await pickUser(context, status: 'ACTIVE');
          if (u == null || !context.mounted) return;
          if (await showRequestLabsSheet(context, ref, u['id'])) ref.invalidate(_allLabsProvider);
        },
        icon: const Icon(Icons.add),
        label: Text(t('request_tests')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'UPLOADED', label: Text(t('status_UPLOADED'))),
              ButtonSegment(value: 'REQUESTED', label: Text(t('status_REQUESTED'))),
              ButtonSegment(value: 'REVIEWED', label: Text(t('status_REVIEWED'))),
            ],
            selected: {status},
            onSelectionChanged: (s) => setState(() => status = s.first),
          ),
        ),
        Expanded(
          child: AsyncView<List>(
            value: labs,
            builder: (items) => items.isEmpty
                ? EmptyState(icon: Icons.biotech_outlined, text: t('no_lab_tests'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    children: items
                        .map((l) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: GestureDetector(onDoubleTap: () => openUser(context, l['userId']), child: LabAdminCard(test: l, showUser: true, onChanged: () => ref.invalidate(_allLabsProvider))),
                            ))
                        .toList(),
                  ),
          ),
        ),
      ]),
    );
  }
}

// ================= Broadcast =================
final _broadcastsProvider = FutureProvider.autoDispose<List>((ref) async => (await ref.read(apiProvider).get('/admin/broadcasts'))['items'] as List);

class BroadcastScreen extends ConsumerStatefulWidget {
  const BroadcastScreen({super.key});
  @override
  ConsumerState<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends ConsumerState<BroadcastScreen> {
  final title = TextEditingController();
  final body = TextEditingController();
  String audience = 'active';
  final List<Json> custom = [];
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(_broadcastsProvider);
    const audiences = ['all', 'active', 'expiring', 'inactive', 'pending', 'expired', 'custom'];
    return Scaffold(
      appBar: AppBar(title: Text(t('broadcast'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('audience'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: audiences.map((a) => ChoiceChip(label: Text(t('aud_$a')), selected: audience == a, onSelected: (_) => setState(() => audience = a))).toList()),
        if (audience == 'custom') ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ...custom.map((u) => InputChip(label: Text(u['name']), onDeleted: () => setState(() => custom.remove(u)))),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(t('add_subscriber')),
              onPressed: () async {
                final u = await pickUser(context);
                if (u != null && !custom.any((x) => x['id'] == u['id'])) setState(() => custom.add(u));
              },
            ),
          ]),
        ],
        const SizedBox(height: 12),
        TextField(controller: title, decoration: InputDecoration(labelText: t('title'))),
        const SizedBox(height: 10),
        TextField(controller: body, maxLines: 4, decoration: InputDecoration(labelText: t('message'))),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: busy
              ? null
              : () async {
                  if (title.text.trim().isEmpty || body.text.trim().isEmpty) return;
                  if (!await confirm(context, t('broadcast_q'))) return;
                  setState(() => busy = true);
                  if (!context.mounted) return;
                  final r = await runAction(context, () => ref.read(apiProvider).post('/admin/broadcasts', {'title': title.text.trim(), 'body': body.text.trim(), 'audience': audience, 'userIds': custom.map((u) => u['id']).toList()}));
                  if (r != null && context.mounted) {
                    toast(context, t('sent_to_n').replaceAll('{n}', '${r['sentCount']}'));
                    title.clear();
                    body.clear();
                    ref.invalidate(_broadcastsProvider);
                  }
                  if (mounted) setState(() => busy = false);
                },
          icon: const Icon(Icons.send),
          label: Text(t('send')),
        ),
        SectionTitle(t('history')),
        AsyncView<List>(
          value: history,
          builder: (items) => Column(
            children: items
                .map((b) => ListTile(
                      leading: const Icon(Icons.campaign_outlined),
                      title: Text(b['title']),
                      subtitle: Text('${b['body']}\n${t('aud_${b['audience']}')} · ${b['sentCount']} · ${fmtDateTime(b['createdAt'], currentLocale)}'),
                      isThreeLine: true,
                    ))
                .toList(),
          ),
        ),
      ]),
    );
  }
}

// ================= Weekly reports =================
class WeeklyReportsScreen extends ConsumerStatefulWidget {
  const WeeklyReportsScreen({super.key});
  @override
  ConsumerState<WeeklyReportsScreen> createState() => _WeeklyReportsScreenState();
}

class _WeeklyReportsScreenState extends ConsumerState<WeeklyReportsScreen> {
  String? week;
  Json? data;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/admin/weekly-reports', query: {if (week != null) 'weekStart': week});
      if (mounted) setState(() => data = r as Json);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final weeks = (data?['weeks'] as List?) ?? [];
    final items = ((data?['items'] as List?) ?? []).cast<Json>()..sort((a, b) => ((b['data']['adherence']['score'] ?? -1) as num).compareTo((a['data']['adherence']['score'] ?? -1) as num));
    return Scaffold(
      appBar: AppBar(title: Text(t('weekly_reports')), actions: [
        IconButton(
          tooltip: t('generate_now'),
          icon: const Icon(Icons.refresh),
          onPressed: () async {
            await runAction(context, () => ref.read(apiProvider).post('/admin/weekly-reports/run'), success: t('done_ok'));
            week = null;
            _load();
          },
        ),
      ]),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(t('weekly_reports_hint'), style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              if (weeks.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: data?['weekStart'],
                  decoration: InputDecoration(labelText: t('week')),
                  items: weeks.map((w) => DropdownMenuItem<String>(value: w['weekStart'], child: Text('${w['weekStart']} → ${w['weekEnd']}'))).toList(),
                  onChanged: (v) {
                    week = v;
                    _load();
                  },
                ),
              const SizedBox(height: 12),
              if (items.isEmpty) EmptyState(icon: Icons.summarize_outlined, text: t('no_reports_yet')),
              ...items.map((r) {
                final d = r['data'] as Json;
                final a = d['adherence'] as Json;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: Row(children: [
                      ScoreRing(score: a['score'], size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r['user']['name'], style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${t('weight')}: ${d['weight']['change'] ?? '-'} kg · ${t('avg_calories')}: ${d['nutrition']['avgCalories'] ?? '-'} · ${t('workouts')}: ${d['workouts']['done']}/${d['workouts']['scheduled']}', style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                      IconButton(icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: () => sharePdfFromData(context, d)),
                    ]),
                  ),
                );
              }),
            ]),
    );
  }
}
