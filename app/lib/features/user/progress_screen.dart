import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/charts.dart';
import '../common/providers.dart';
import 'log_sheets.dart';
import 'photos_screen.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(progressProvider);
    final days = ref.watch(progressDaysProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_progress')), actions: [
        IconButton(icon: const Icon(Icons.photo_library_outlined), tooltip: t('progress_photos'), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PhotosScreen()))),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => showMeasurementSheet(context, ref), icon: const Icon(Icons.monitor_weight_outlined), label: Text(t('log_weight'))),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(progressProvider.future),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
          Center(
            child: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 7, label: Text('7')), ButtonSegment(value: 30, label: Text('30')), ButtonSegment(value: 90, label: Text('90'))],
              selected: {days},
              onSelectionChanged: (s) => ref.read(progressDaysProvider.notifier).state = s.first,
            ),
          ),
          const SizedBox(height: 12),
          AsyncView<Json>(value: p, onRetry: () => ref.invalidate(progressProvider), builder: (d) => ProgressBody(data: d)),
        ]),
      ),
    );
  }
}

/// Shared between the user and admin views.
class ProgressBody extends StatelessWidget {
  final Json data;
  const ProgressBody({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final adh = data['adherence'] as Json?;
    final w = data['weight'] as Json?;
    final measurements = (data['measurements'] as List).cast<Json>();
    final weights = measurements.where((m) => m['weightKg'] != null).map((m) => (m['date'] as String, (m['weightKg'] as num).toDouble())).toList();
    final cal = (data['calories'] as List).cast<Json>().map((c) => (c['date'] as String, (c['calories'] as num).toDouble())).toList();
    final target = (adh?['days'] as List?)?.cast<Json>().map((d) => d['calorieTarget']).firstWhere((v) => v != null, orElse: () => null) as num?;
    final moods = (data['moods'] as List).cast<Json>();
    final sleeps = (data['sleeps'] as List).cast<Json>();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (adh != null)
        AppCard(
          child: Row(children: [
            ScoreRing(score: adh['score'], size: 96, label: t('commitment')),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _kv(t('meals_on_time'), adh['mealsOnTimePct']),
                _kv(t('meals_late'), adh['mealsLatePct']),
                _kv(t('workouts_done'), adh['exerciseCompletionPct']),
                _kv(t('sleep_logged'), adh['sleepLoggedPct']),
                Text('🔥 ${t('streak')}: ${adh['streak']} ${t('days')}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      if (w != null) ...[
        const SizedBox(height: 12),
        StatGrid(children: [
          StatTile(label: t('start_weight'), value: '${numFmt(w['start'], digits: 1)} kg', icon: Icons.flag_outlined),
          StatTile(label: t('current_weight'), value: '${numFmt(w['current'], digits: 1)} kg', icon: Icons.monitor_weight_outlined),
          StatTile(label: t('change'), value: w['change'] == null ? '-' : '${(w['change'] as num) > 0 ? '+' : ''}${numFmt(w['change'], digits: 1)} kg', icon: Icons.trending_down, color: (w['change'] ?? 0) <= 0 ? okColor : warnColor),
          StatTile(label: t('target_weight'), value: w['target'] == null ? '-' : '${numFmt(w['target'], digits: 1)} kg', icon: Icons.emoji_events_outlined, color: warnColor),
        ]),
      ],
      SectionTitle(t('weight')),
      AppCard(child: SimpleLineChart(points: weights, target: (w?['target'] as num?)?.toDouble())),
      SectionTitle(t('calories')),
      AppCard(child: SimpleBarChart(bars: cal, target: target?.toDouble())),
      if (sleeps.isNotEmpty) ...[
        SectionTitle(t('sleep_hours')),
        AppCard(child: SimpleBarChart(bars: sleeps.map((s) => (s['date'] as String, (s['durationMin'] as num) / 60)).toList(), color: Colors.indigo, fmt: (v) => v.toStringAsFixed(1))),
      ],
      if (moods.isNotEmpty) ...[
        SectionTitle(t('mood_energy')),
        AppCard(
          child: Column(children: [
            SimpleLineChart(points: moods.map((m) => (m['date'] as String, (m['mood'] as num).toDouble())).toList(), color: Colors.orange, height: 120),
            SimpleLineChart(points: moods.map((m) => (m['date'] as String, (m['energy'] as num).toDouble())).toList(), color: Colors.purple, height: 120),
          ]),
        ),
      ],
      if (measurements.isNotEmpty) ...[
        SectionTitle(t('measurements')),
        AppCard(
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              columns: [t('date'), t('m_weightKg'), t('m_waistCm'), t('m_chestCm'), t('m_hipsCm'), t('m_armCm'), t('m_thighCm'), t('m_bodyFatPct')].map((c) => DataColumn(label: Text(c))).toList(),
              rows: measurements.reversed.take(30).map((m) => DataRow(cells: [
                    DataCell(Text(m['date'])),
                    ...['weightKg', 'waistCm', 'chestCm', 'hipsCm', 'armCm', 'thighCm', 'bodyFatPct'].map((k) => DataCell(Text(m[k] == null ? '-' : numFmt(m[k], digits: 1)))),
                  ])).toList(),
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _kv(String k, dynamic v) => Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(children: [Expanded(child: Text(k)), Text(v == null ? '-' : '$v%', style: const TextStyle(fontWeight: FontWeight.w700))]));
}
