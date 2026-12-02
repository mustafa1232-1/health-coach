import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/providers.dart';
import 'today_screen.dart' show foodName;

double kcalFor(Json food, num qty) => (food['calories'] as num) * qty / ((food['unitAmount'] as num?) ?? 1);

class _Line {
  final Json food;
  final TextEditingController qty;
  _Line(this.food, num q) : qty = TextEditingController(text: q % 1 == 0 ? q.toInt().toString() : q.toString());
  num get q => num.tryParse(qty.text.replaceAll(',', '.')) ?? 0;
  double get kcal => kcalFor(food, q);
}

/// Log a course meal: pick option, adjust eaten quantities, app computes calories.
Future<void> showMealLogSheet(BuildContext context, WidgetRef ref, Json meal) async {
  await showAppSheet(context, title: meal['name'], builder: (c) => _MealLogForm(meal: meal));
  ref.invalidate(todayProvider);
}

class _MealLogForm extends ConsumerStatefulWidget {
  final Json meal;
  const _MealLogForm({required this.meal});
  @override
  ConsumerState<_MealLogForm> createState() => _MealLogFormState();
}

class _MealLogFormState extends ConsumerState<_MealLogForm> {
  late final options = (widget.meal['options'] as List).cast<Json>();
  late int optionIndex = 0;
  late List<_Line> lines;
  bool busy = false;
  final note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final log = widget.meal['log'] as Json?;
    if (log != null && log['optionId'] != null) {
      final i = options.indexWhere((o) => o['id'] == log['optionId']);
      if (i >= 0) optionIndex = i;
    }
    _load();
    if (log != null && (log['items'] as List?)?.isNotEmpty == true) {
      // prefill with what was logged
      for (final it in (log['items'] as List)) {
        final l = lines.where((x) => x.food['id'] == it['foodId']);
        if (l.isNotEmpty) l.first.qty.text = numFmt(it['quantity'], digits: (it['quantity'] as num) % 1 == 0 ? 0 : 1);
      }
    }
  }

  void _load() {
    lines = (options[optionIndex]['items'] as List).map((it) => _Line(it['food'] as Json, it['quantity'] as num)).toList();
  }

  Future<void> _submit({bool skip = false}) async {
    setState(() => busy = true);
    final ok = await runAction(
      context,
      () => ref.read(apiProvider).post('/me/meal-logs', {
        'courseMealId': widget.meal['id'],
        'optionId': options[optionIndex]['id'],
        'date': ref.read(selectedDateProvider),
        'skipped': skip,
        'note': note.text.trim(),
        'items': skip ? [] : lines.where((l) => l.q > 0).map((l) => {'foodId': l.food['id'], 'quantity': l.q}).toList(),
      }),
      success: t('saved'),
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (ok != null) Navigator.pop(context);
  }

  Future<void> _addFood() async {
    final f = await pickFood(context);
    if (f != null) setState(() => lines.add(_Line(f, f['unitAmount'] ?? 1)));
  }

  @override
  Widget build(BuildContext context) {
    final total = lines.fold<double>(0, (a, l) => a + l.kcal);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      if (options.length > 1) ...[
        Text(t('choose_option'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: List.generate(options.length, (i) => ChoiceChip(
                label: Text(options[i]['label'] ?? (i == 0 ? t('main_option') : '${t('alternative')} $i')),
                selected: optionIndex == i,
                onSelected: (_) => setState(() {
                  optionIndex = i;
                  _load();
                }),
              )),
        ),
        const SizedBox(height: 12),
      ],
      Text(t('how_much_did_you_eat'), style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 8),
      ...lines.map((l) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(foodName(l.food), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${numFmt(l.kcal)} kcal', style: Theme.of(context).textTheme.bodySmall),
              ])),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: l.qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(suffixText: t('unit_${l.food['unit']}'), isDense: true),
                ),
              ),
            ]),
          )),
      TextButton.icon(onPressed: _addFood, icon: const Icon(Icons.add), label: Text(t('add_item'))),
      TextField(controller: note, decoration: InputDecoration(labelText: t('note_optional'))),
      const SizedBox(height: 16),
      AppCard(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Row(children: [Text(t('total')), const Spacer(), Text('${numFmt(total)} kcal', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))]),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: busy ? null : () => _submit(), child: Text(t('save_meal'))),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: busy ? null : () => _submit(skip: true), child: Text(t('i_skipped_meal'))),
    ]);
  }
}

/// Searchable food picker (user food library).
Future<Json?> pickFood(BuildContext context) => showAppSheet<Json>(context, title: t('choose_food'), builder: (c) => const _FoodPicker());

class _FoodPicker extends ConsumerStatefulWidget {
  const _FoodPicker();
  @override
  ConsumerState<_FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends ConsumerState<_FoodPicker> {
  String q = '';
  List items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _search();
  }

  Future<void> _search() async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/me/foods', query: {'q': q});
      if (mounted) setState(() => items = r['items'] as List);
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TextField(
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search_food')),
          onChanged: (v) {
            q = v;
            _search();
          },
        ),
      ),
      if (loading) const LinearProgressIndicator(),
      Expanded(
        child: ListView.builder(
          itemCount: items.length,
          itemBuilder: (c, i) {
            final f = items[i] as Json;
            return ListTile(
              title: Text(foodName(f)),
              subtitle: Text('${ltr('${numFmt(f['calories'])} kcal / ${numFmt(f['unitAmount'], digits: (f['unitAmount'] as num) % 1 == 0 ? 0 : 1)} ${t('unit_${f['unit']}')}')}'),
              onTap: () => Navigator.pop(context, f),
            );
          },
        ),
      ),
    ]);
  }
}

/// Extra food not in the course (from library or manual calories)
Future<void> showExtraFoodSheet(BuildContext context, WidgetRef ref, String date) async {
  await showAppSheet(context, title: t('add_other_food'), builder: (c) => _ExtraFoodForm(date: date));
  ref.invalidate(todayProvider);
}

class _ExtraFoodForm extends ConsumerStatefulWidget {
  final String date;
  const _ExtraFoodForm({required this.date});
  @override
  ConsumerState<_ExtraFoodForm> createState() => _ExtraFoodFormState();
}

class _ExtraFoodFormState extends ConsumerState<_ExtraFoodForm> {
  Json? food;
  final qty = TextEditingController(text: '1');
  final name = TextEditingController();
  final kcal = TextEditingController();
  bool manual = false;

  @override
  Widget build(BuildContext context) {
    final q = num.tryParse(qty.text) ?? 0;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      SegmentedButton<bool>(
        segments: [ButtonSegment(value: false, label: Text(t('from_library'))), ButtonSegment(value: true, label: Text(t('manual')))],
        selected: {manual},
        onSelectionChanged: (s) => setState(() => manual = s.first),
      ),
      const SizedBox(height: 16),
      if (!manual) ...[
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          title: Text(food == null ? t('choose_food') : foodName(food!)),
          trailing: const Icon(Icons.search),
          onTap: () async {
            final f = await pickFood(context);
            if (f != null) setState(() => food = f);
          },
        ),
        const SizedBox(height: 12),
        TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t('quantity'), suffixText: food == null ? null : t('unit_${food!['unit']}'))),
        if (food != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text('= ${numFmt(kcalFor(food!, q))} kcal', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
      ] else ...[
        TextField(controller: name, decoration: InputDecoration(labelText: t('food_name'))),
        const SizedBox(height: 12),
        TextField(controller: kcal, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('calories'), suffixText: 'kcal')),
      ],
      const SizedBox(height: 20),
      FilledButton(
        onPressed: () async {
          final items = manual
              ? [
                  {'name': name.text.trim(), 'quantity': 1, 'unit': 'serving', 'calories': num.tryParse(kcal.text) ?? 0}
                ]
              : [
                  {'foodId': food?['id'], 'quantity': q}
                ];
          if ((!manual && food == null) || (manual && name.text.trim().isEmpty)) return;
          final r = await runAction(context, () => ref.read(apiProvider).post('/me/meal-logs', {'date': widget.date, 'items': items}), success: t('saved'));
          if (r != null && context.mounted) Navigator.pop(context);
        },
        child: Text(t('save')),
      ),
    ]);
  }
}

/// Sleep log
Future<void> showSleepSheet(BuildContext context, WidgetRef ref, String date, Json plan, Json? log) async {
  await showAppSheet(context, title: t('log_sleep'), builder: (c) => _SleepForm(date: date, plan: plan, log: log));
  ref.invalidate(todayProvider);
}

class _SleepForm extends ConsumerStatefulWidget {
  final String date;
  final Json plan;
  final Json? log;
  const _SleepForm({required this.date, required this.plan, this.log});
  @override
  ConsumerState<_SleepForm> createState() => _SleepFormState();
}

class _SleepFormState extends ConsumerState<_SleepForm> {
  late String bed = widget.log?['bedTime'] ?? widget.plan['bedTime'];
  late String wake = widget.log?['wakeTime'] ?? widget.plan['wakeTime'];
  late int quality = (widget.log?['quality'] as num?)?.toInt() ?? 3;

  Future<String?> _pick(String v) async {
    final p = v.split(':');
    final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
    return r == null ? null : '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      ListTile(leading: const Icon(Icons.bedtime_outlined), title: Text(t('slept_at')), trailing: Text(fmtHm(bed, currentLocale), style: const TextStyle(fontWeight: FontWeight.w700)), onTap: () async {
        final v = await _pick(bed);
        if (v != null) setState(() => bed = v);
      }),
      ListTile(leading: const Icon(Icons.wb_sunny_outlined), title: Text(t('woke_at')), trailing: Text(fmtHm(wake, currentLocale), style: const TextStyle(fontWeight: FontWeight.w700)), onTap: () async {
        final v = await _pick(wake);
        if (v != null) setState(() => wake = v);
      }),
      const SizedBox(height: 8),
      Text(t('sleep_quality'), style: Theme.of(context).textTheme.labelLarge),
      Slider(value: quality.toDouble(), min: 1, max: 5, divisions: 4, label: '$quality', onChanged: (v) => setState(() => quality = v.round())),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () async {
          final r = await runAction(context, () => ref.read(apiProvider).post('/me/sleep-logs', {'date': widget.date, 'bedTime': bed, 'wakeTime': wake, 'quality': quality}), success: t('saved'));
          if (r != null && context.mounted) Navigator.pop(context);
        },
        child: Text(t('save')),
      ),
    ]);
  }
}

/// Weight & body measurements
Future<void> showMeasurementSheet(BuildContext context, WidgetRef ref) async {
  await showAppSheet(context, title: t('add_measurement'), builder: (c) => const _MeasurementForm());
  ref.invalidate(progressProvider);
  ref.invalidate(meProvider);
}

class _MeasurementForm extends ConsumerStatefulWidget {
  const _MeasurementForm();
  @override
  ConsumerState<_MeasurementForm> createState() => _MeasurementFormState();
}

class _MeasurementFormState extends ConsumerState<_MeasurementForm> {
  final fields = {for (final k in ['weightKg', 'waistCm', 'chestCm', 'hipsCm', 'armCm', 'thighCm', 'bodyFatPct']) k: TextEditingController()};

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      ...fields.entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: e.value,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t('m_${e.key}'), suffixText: e.key == 'weightKg' ? 'kg' : e.key == 'bodyFatPct' ? '%' : 'cm'),
            ),
          )),
      FilledButton(
        onPressed: () async {
          final body = <String, dynamic>{'date': today()};
          fields.forEach((k, c) {
            final v = num.tryParse(c.text.replaceAll(',', '.'));
            if (v != null) body[k] = v;
          });
          if (body.length == 1) return;
          final r = await runAction(context, () => ref.read(apiProvider).post('/me/measurements', body), success: t('saved'));
          if (r != null && context.mounted) Navigator.pop(context);
        },
        child: Text(t('save')),
      ),
    ]);
  }
}
