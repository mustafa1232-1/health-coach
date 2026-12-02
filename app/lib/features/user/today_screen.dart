import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/notifications_screen.dart';
import '../common/providers.dart';
import 'exercise_screen.dart';
import 'log_sheets.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(todayProvider);
    final date = ref.watch(selectedDateProvider);
    final isToday = date == today();
    final user = ref.watch(sessionProvider).user;
    final unread = (ref.watch(notificationsProvider).value?['unread'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t('hello')} ${(user?['name'] ?? '').toString().split(' ').first} 👋', style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(fmtDate(date, currentLocale), style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [
          IconButton(
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_none)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(todayProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            _DateBar(date: date),
            const _SubscriptionBanner(),
            AsyncView<Json>(
              value: day,
              onRetry: () => ref.invalidate(todayProvider),
              builder: (d) => d['course'] == null ? EmptyState(icon: Icons.hourglass_empty_rounded, text: t('no_course_yet')) : _DayBody(day: d, editable: date.compareTo(today()) <= 0, isToday: isToday),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateBar extends ConsumerWidget {
  final String date;
  const _DateBar({required this.date});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = DateTime.parse(date);
    void go(int delta) => ref.read(selectedDateProvider.notifier).state = ymd(d.add(Duration(days: delta)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        IconButton(onPressed: () => go(-1), icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: Center(
            child: TextButton(
              onPressed: () async {
                final p = await showDatePicker(context: context, initialDate: d, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 30)));
                if (p != null) ref.read(selectedDateProvider.notifier).state = ymd(p);
              },
              child: Text(date == today() ? t('today') : fmtDate(date, currentLocale)),
            ),
          ),
        ),
        IconButton(onPressed: () => go(1), icon: const Icon(Icons.chevron_right)),
      ]),
    );
  }
}

class _SubscriptionBanner extends ConsumerWidget {
  const _SubscriptionBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final left = (me?['subscription']?['daysLeft'] as num?)?.toInt();
    if (left == null || left > 7) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        color: warnColor.withValues(alpha: .15),
        child: Row(children: [
          const Icon(Icons.timer_outlined, color: warnColor),
          const SizedBox(width: 10),
          Expanded(child: Text(t('sub_ends_in').replaceAll('{d}', '$left'))),
        ]),
      ),
    );
  }
}

class _DayBody extends ConsumerWidget {
  final Json day;
  final bool editable;
  final bool isToday;
  const _DayBody({required this.day, required this.editable, required this.isToday});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meals = (day['meals'] as List).cast<Json>();
    final exercises = (day['exercises'] as List).cast<Json>();
    final sleep = day['sleep'] as Json?;
    final sleepLog = day['sleepLog'] as Json?;
    final course = day['course'] as Json;
    final totals = day['totals'] as Json;
    final target = (course['dailyCalorieTarget'] as num?)?.toDouble();
    final cal = (totals['calories'] as num).toDouble();

    final total = meals.length + exercises.length + (sleep != null ? 1 : 0);
    final done = meals.where((m) => m['log'] != null && m['log']['status'] != 'SKIPPED').length + exercises.where((e) => e['log']?['completed'] == true).length + (sleepLog != null ? 1 : 0);
    final score = total == 0 ? null : done / total * 100;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Row(children: [
          ScoreRing(score: score, label: t('done')),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(course['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              Text('${t('calories')}: ${ltr('${numFmt(cal)}${target != null ? ' / ${numFmt(target)}' : ''} kcal')}'),
              if (target != null) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(value: (cal / target).clamp(0, 1), minHeight: 8, borderRadius: BorderRadius.circular(8), color: cal > target * 1.1 ? badColor : okColor),
              ],
              const SizedBox(height: 6),
              Text('${t('protein')} ${totals['protein']}g · ${t('carbs')} ${totals['carbs']}g · ${t('fat')} ${totals['fat']}g', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      _WaterCard(water: day['water'] as Json, editable: editable),
      if (meals.isNotEmpty) SectionTitle(t('meals')),
      ...meals.map((m) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _MealCard(meal: m, editable: editable))),
      ...((day['extraMeals'] as List).cast<Json>().map((l) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Row(children: [
                const Icon(Icons.fastfood_outlined),
                const SizedBox(width: 10),
                Expanded(child: Text((l['items'] as List).map((i) => '${i['name']} ×${numFmt(i['quantity'], digits: (i['quantity'] as num) % 1 == 0 ? 0 : 1)}').join('، '))),
                Text('${numFmt(l['totalCalories'])} kcal', style: const TextStyle(fontWeight: FontWeight.w700)),
                if (editable)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await runAction(context, () => ref.read(apiProvider).delete('/me/meal-logs/${l['id']}'));
                      ref.invalidate(todayProvider);
                    },
                  ),
              ]),
            ),
          ))),
      if (editable)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(onPressed: () => showExtraFoodSheet(context, ref, day['date']), icon: const Icon(Icons.add), label: Text(t('add_other_food'))),
        ),
      if (exercises.isNotEmpty) SectionTitle(t('workouts')),
      ...exercises.map((e) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _ExerciseCard(item: e, date: day['date'], editable: editable))),
      if (sleep != null) ...[
        SectionTitle(t('sleep')),
        AppCard(
          onTap: editable ? () => showSleepSheet(context, ref, day['date'], sleep, sleepLog) : null,
          child: Row(children: [
            const Icon(Icons.bedtime_outlined, color: Colors.indigo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t('bedtime')} ${fmtHm(sleep['bedTime'], currentLocale)} → ${t('wake')} ${fmtHm(sleep['wakeTime'], currentLocale)}'),
                if (sleepLog != null) Text('${t('you_slept')} ${(sleepLog['durationMin'] / 60).toStringAsFixed(1)} ${t('hours')}', style: Theme.of(context).textTheme.bodySmall),
                if ((sleep['notes'] ?? '').toString().isNotEmpty) Text(sleep['notes'], style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            sleepLog != null ? StatusChip(sleepLog['status']) : Text(t('log'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
          ]),
        ),
      ],
      if (isToday) ...[SectionTitle(t('mood_energy')), _MoodCard(mood: day['mood'] as Json?)],
    ]);
  }
}

class _WaterCard extends ConsumerWidget {
  final Json water;
  final bool editable;
  const _WaterCard({required this.water, required this.editable});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = (water['totalMl'] as num).toInt();
    final target = (water['targetMl'] as num?)?.toInt() ?? 2500;
    final date = ref.watch(selectedDateProvider);
    Future<void> add(int ml) async {
      await runAction(context, () => ref.read(apiProvider).post('/me/water', {'amountMl': ml, 'date': date}));
      ref.invalidate(todayProvider);
    }

    final glasses = (target / 250).ceil();
    final filled = (total / 250).floor();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.water_drop, color: infoColor),
          const SizedBox(width: 8),
          Expanded(child: Text('${t('water')}: ${ltr('${numFmt(total)} / ${numFmt(target)} ml')}', style: const TextStyle(fontWeight: FontWeight.w700))),
          if (editable) IconButton.outlined(onPressed: total > 0 ? () => add(-1) : null, icon: const Icon(Icons.remove), visualDensity: VisualDensity.compact),
          if (editable) const SizedBox(width: 6),
          if (editable) IconButton.filled(onPressed: () => add(250), icon: const Icon(Icons.add), visualDensity: VisualDensity.compact),
        ]),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: List.generate(glasses.clamp(1, 16), (i) => Icon(i < filled ? Icons.local_drink : Icons.local_drink_outlined, color: i < filled ? infoColor : Theme.of(context).colorScheme.outlineVariant)),
        ),
      ]),
    );
  }
}

class _MealCard extends ConsumerWidget {
  final Json meal;
  final bool editable;
  const _MealCard({required this.meal, required this.editable});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = (meal['options'] as List).cast<Json>();
    final primary = options.firstWhere((o) => o['isPrimary'] == true, orElse: () => options.first);
    final log = meal['log'] as Json?;
    return AppCard(
      onTap: editable ? () => showMealLogSheet(context, ref, meal) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(8)),
            child: Text(fmtHm(meal['time'], currentLocale), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(meal['name'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
          if (log != null) StatusChip(log['status']) else if (editable) Text(t('log'), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        ...(primary['items'] as List).map((it) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(children: [
                const Text('• '),
                Expanded(child: Text('${foodName(it['food'])} — ${numFmt(it['quantity'], digits: (it['quantity'] as num) % 1 == 0 ? 0 : 1)} ${t('unit_${it['food']['unit']}')}')),
                Text('${numFmt(it['macros']['calories'])} kcal', style: Theme.of(context).textTheme.bodySmall),
              ]),
            )),
        if (options.length > 1) Text(options.length == 2 ? '+ ${t('one_alternative')}' : '+ ${options.length - 1} ${t('alternatives')}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
        if ((meal['notes'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('📝 ${meal['notes']}', style: Theme.of(context).textTheme.bodySmall)),
        if (log != null) ...[
          const Divider(),
          Text(log['status'] == 'SKIPPED' ? t('skipped') : '${t('you_ate')} ${numFmt(log['totalCalories'])} kcal', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

String foodName(Json f) => currentLocale == 'en' && (f['nameEn'] ?? '').toString().isNotEmpty ? f['nameEn'] : f['name'];
String exerciseName(Json e) => currentLocale == 'en' && (e['nameEn'] ?? '').toString().isNotEmpty ? e['nameEn'] : e['name'];

String exerciseDose(Json item) {
  final parts = <String>[];
  if (item['sets'] != null) parts.add('${item['sets']} ${t('sets')}');
  if (item['reps'] != null) parts.add('${item['reps']} ${t('reps')}');
  if (item['durationSec'] != null) {
    final s = (item['durationSec'] as num).toInt();
    parts.add(s >= 60 ? '${(s / 60).toStringAsFixed(s % 60 == 0 ? 0 : 1)} ${t('min')}' : '$s ${t('sec')}');
  }
  return parts.join(' × ');
}

class _ExerciseCard extends ConsumerWidget {
  final Json item;
  final String date;
  final bool editable;
  const _ExerciseCard({required this.item, required this.date, required this.editable});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = item['exercise'] as Json;
    final log = item['log'] as Json?;
    final done = log?['completed'] == true;
    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseScreen(item: item, date: date, editable: editable))),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 56,
            height: 56,
            child: (ex['thumbnailUrl'] ?? '').toString().isNotEmpty
                ? NetImage(ex['thumbnailUrl'])
                : Container(color: Theme.of(context).colorScheme.secondaryContainer, child: Icon(ex['videoUrl'] != null ? Icons.play_circle_fill : Icons.fitness_center)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(exerciseName(ex), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text([if (item['time'] != null) fmtHm(item['time'], currentLocale), exerciseDose(item)].where((s) => s.isNotEmpty).join(' · '), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        if (editable)
          IconButton(
            icon: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, color: done ? okColor : null, size: 30),
            onPressed: () async {
              if (done) {
                await runAction(context, () => ref.read(apiProvider).delete('/me/exercise-logs/${log!['id']}'));
              } else {
                await runAction(context, () => ref.read(apiProvider).post('/me/exercise-logs', {'courseExerciseId': item['id'], 'date': date, 'completedSets': item['sets']}));
              }
              ref.invalidate(todayProvider);
            },
          ),
      ]),
    );
  }
}

class _MoodCard extends ConsumerStatefulWidget {
  final Json? mood;
  const _MoodCard({this.mood});
  @override
  ConsumerState<_MoodCard> createState() => _MoodCardState();
}

class _MoodCardState extends ConsumerState<_MoodCard> {
  late int mood = (widget.mood?['mood'] as num?)?.toInt() ?? 0;
  late int energy = (widget.mood?['energy'] as num?)?.toInt() ?? 0;
  static const moods = ['😞', '😕', '😐', '🙂', '😄'];
  static const energies = ['🪫', '😴', '⚡', '💪', '🔥'];

  Future<void> _save() async {
    if (mood == 0 || energy == 0) return;
    await runAction(context, () => ref.read(apiProvider).post('/me/mood', {'mood': mood, 'energy': energy}), success: t('saved'));
  }

  Widget _row(String label, List<String> icons, int value, ValueChanged<int> onTap) => Row(children: [
        SizedBox(width: 70, child: Text(label)),
        ...List.generate(5, (i) => Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  onTap(i + 1);
                  _save();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: value == i + 1 ? Theme.of(context).colorScheme.primaryContainer : null, borderRadius: BorderRadius.circular(12)),
                  child: Center(child: Text(icons[i], style: TextStyle(fontSize: value == i + 1 ? 28 : 22))),
                ),
              ),
            )),
      ]);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(children: [
        _row(t('mood'), moods, mood, (v) => setState(() => mood = v)),
        const SizedBox(height: 8),
        _row(t('energy'), energies, energy, (v) => setState(() => energy = v)),
      ]),
    );
  }
}
