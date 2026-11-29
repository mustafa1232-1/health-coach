import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import '../user/today_screen.dart' show foodName, exerciseName;
import 'library_pickers.dart';
import 'user_picker.dart';

// ---------- editable model ----------
class EItem {
  Json food;
  double qty;
  EItem(this.food, this.qty);
  double get kcal => (food['calories'] as num) * qty / ((food['unitAmount'] as num?) ?? 1);
}

class EOption {
  String? label;
  List<EItem> items;
  EOption({this.label, List<EItem>? items}) : items = items ?? [];
  double get kcal => items.fold(0, (a, i) => a + i.kcal);
}

class EMeal {
  String name;
  String time;
  int reminder;
  List<int> days;
  String notes;
  List<EOption> options;
  EMeal({required this.name, required this.time, this.reminder = 30, List<int>? days, this.notes = '', List<EOption>? options})
      : days = days ?? [1, 2, 3, 4, 5, 6, 7],
        options = options ?? [EOption()];
}

class EExercise {
  Json exercise;
  String? time;
  int reminder;
  List<int> days;
  int? sets, reps, durationSec, restSec;
  String notes;
  EExercise(this.exercise, {this.time, this.reminder = 15, List<int>? days, this.sets, this.reps, this.durationSec, this.restSec = 60, this.notes = ''}) : days = days ?? [1, 2, 3, 4, 5, 6, 7];
}

class ESleep {
  String bed, wake, notes;
  int reminder;
  ESleep({this.bed = '23:00', this.wake = '07:00', this.reminder = 30, this.notes = ''});
}

String hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay tod(String s) => TimeOfDay(hour: int.parse(s.split(':')[0]), minute: int.parse(s.split(':')[1]));

class CourseEditorScreen extends ConsumerStatefulWidget {
  final String? courseId;
  final String? userId;
  final String? userName;
  final bool isTemplate;
  const CourseEditorScreen({super.key, this.courseId, this.userId, this.userName, this.isTemplate = false});
  @override
  ConsumerState<CourseEditorScreen> createState() => _CourseEditorScreenState();
}

class _CourseEditorScreenState extends ConsumerState<CourseEditorScreen> {
  bool loading = false, saving = false;
  final title = TextEditingController();
  final description = TextEditingController();
  final calories = TextEditingController();
  final water = TextEditingController(text: '2500');
  final protein = TextEditingController();
  Json? user;
  DateTime? start = DateTime.now(), end;
  List<EMeal> meals = [];
  List<EExercise> exercises = [];
  ESleep? sleep;
  late bool isTemplate = widget.isTemplate;

  @override
  void initState() {
    super.initState();
    if (widget.userId != null) user = {'id': widget.userId, 'name': widget.userName ?? ''};
    if (widget.courseId != null) _load(widget.courseId!, asCopy: false);
  }

  Future<void> _load(String id, {required bool asCopy}) async {
    setState(() => loading = true);
    try {
      final c = await ref.read(apiProvider).get('/admin/courses/$id') as Json;
      setState(() {
        if (!asCopy) {
          isTemplate = c['isTemplate'] == true;
          if (c['user'] != null) user = c['user'];
          start = parseDate(c['startDate']);
          end = parseDate(c['endDate']);
        }
        title.text = c['title'] ?? '';
        description.text = c['description'] ?? '';
        calories.text = c['dailyCalorieTarget']?.toString() ?? '';
        water.text = c['waterTargetMl']?.toString() ?? '2500';
        protein.text = c['proteinTargetG']?.toString() ?? '';
        meals = (c['meals'] as List).map((m) => EMeal(
              name: m['name'],
              time: m['time'],
              reminder: m['reminderMinutesBefore'],
              days: (m['daysOfWeek'] as List).cast<int>(),
              notes: m['notes'] ?? '',
              options: (m['options'] as List).map((o) => EOption(label: o['label'], items: (o['items'] as List).map((i) => EItem(i['food'], (i['quantity'] as num).toDouble())).toList())).toList(),
            )).toList();
        exercises = (c['exercises'] as List).map((e) => EExercise(e['exercise'], time: e['time'], reminder: e['reminderMinutesBefore'], days: (e['daysOfWeek'] as List).cast<int>(), sets: e['sets'], reps: e['reps'], durationSec: e['durationSec'], restSec: e['restSec'], notes: e['notes'] ?? '')).toList();
        final s = c['sleep'];
        sleep = s == null ? null : ESleep(bed: s['bedTime'], wake: s['wakeTime'], reminder: s['reminderMinutesBefore'], notes: s['notes'] ?? '');
      });
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  Json _payload() => {
        'title': title.text.trim(),
        'description': description.text.trim(),
        'startDate': isTemplate || start == null ? null : ymd(start!),
        'endDate': isTemplate || end == null ? null : ymd(end!),
        'dailyCalorieTarget': int.tryParse(calories.text),
        'waterTargetMl': int.tryParse(water.text),
        'proteinTargetG': int.tryParse(protein.text),
        'meals': meals
            .map((m) => {
                  'name': m.name,
                  'time': m.time,
                  'reminderMinutesBefore': m.reminder,
                  'daysOfWeek': m.days,
                  'notes': m.notes,
                  'options': m.options.where((o) => o.items.isNotEmpty).map((o) => {'label': o.label, 'items': o.items.map((i) => {'foodId': i.food['id'], 'quantity': i.qty}).toList()}).toList(),
                })
            .where((m) => (m['options'] as List).isNotEmpty)
            .toList(),
        'exercises': exercises
            .map((e) => {
                  'exerciseId': e.exercise['id'],
                  'time': e.time,
                  'reminderMinutesBefore': e.reminder,
                  'daysOfWeek': e.days,
                  'sets': e.sets,
                  'reps': e.reps,
                  'durationSec': e.durationSec,
                  'restSec': e.restSec,
                  'notes': e.notes,
                })
            .toList(),
        'sleep': sleep == null ? null : {'bedTime': sleep!.bed, 'wakeTime': sleep!.wake, 'reminderMinutesBefore': sleep!.reminder, 'notes': sleep!.notes},
      };

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return toast(context, t('title_required'), error: true);
    if (!isTemplate && user == null) return toast(context, t('choose_subscriber_first'), error: true);
    if (meals.any((m) => m.options.every((o) => o.items.isEmpty))) return toast(context, t('meal_needs_items'), error: true);
    setState(() => saving = true);
    final api = ref.read(apiProvider);
    final body = _payload();
    final r = await runAction(
      context,
      () => widget.courseId == null ? api.post('/admin/courses', {...body, 'userId': user?['id'], 'isTemplate': isTemplate}) : api.put('/admin/courses/${widget.courseId}', body),
      success: t('saved'),
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (r != null) Navigator.pop(context, true);
  }

  Future<void> _fromTemplate() async {
    final list = (await ref.read(apiProvider).get('/admin/courses', query: {'template': 'true'}))['items'] as List;
    if (!mounted) return;
    if (list.isEmpty) return toast(context, t('no_templates'));
    final pick = await showAppSheet<Json>(
      context,
      title: t('templates'),
      builder: (c) => ListView(children: list.map((x) => ListTile(leading: const Icon(Icons.copy_all), title: Text(x['title']), onTap: () => Navigator.pop(c, x as Json))).toList()),
    );
    if (pick != null) await _load(pick['id'], asCopy: true);
  }

  double get _dayKcal {
    // average of a typical day: primary option of every daily meal
    return meals.fold(0.0, (a, m) => a + (m.options.isEmpty ? 0 : m.options.first.kcal) * m.days.length / 7);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.courseId == null ? (isTemplate ? t('new_template') : t('new_course')) : t('edit_course')),
          actions: [
            if (widget.courseId == null && !isTemplate) IconButton(onPressed: _fromTemplate, icon: const Icon(Icons.copy_all), tooltip: t('from_template')),
            TextButton(onPressed: saving ? null : _save, child: Text(t('save'))),
          ],
          bottom: TabBar(tabs: [
            Tab(icon: const Icon(Icons.info_outline), text: t('info')),
            Tab(icon: const Icon(Icons.restaurant), text: '${t('food')} (${meals.length})'),
            Tab(icon: const Icon(Icons.fitness_center), text: '${t('exercise')} (${exercises.length})'),
            Tab(icon: const Icon(Icons.bedtime), text: t('sleep')),
          ]),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: [_info(), _mealsTab(), _exercisesTab(), _sleepTab()]),
      ),
    );
  }

  Widget _info() => ListView(padding: const EdgeInsets.all(16), children: [
        if (!isTemplate)
          AppCard(
            onTap: widget.courseId != null
                ? null
                : () async {
                    final u = await pickUser(context);
                    if (u != null) setState(() => user = u);
                  },
            child: Row(children: [
              const Icon(Icons.person_search),
              const SizedBox(width: 12),
              Expanded(child: Text(user == null ? t('choose_subscriber') : '${user!['name']} ${user!['phone'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
              if (widget.courseId == null) const Icon(Icons.arrow_drop_down),
            ]),
          ),
        const SizedBox(height: 12),
        TextField(controller: title, decoration: InputDecoration(labelText: t('course_title'))),
        const SizedBox(height: 12),
        TextField(controller: description, maxLines: 3, decoration: InputDecoration(labelText: t('description'))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: calories, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('daily_calories'), suffixText: 'kcal'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: water, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('water'), suffixText: 'ml'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: protein, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('protein'), suffixText: 'g'))),
        ]),
        if (meals.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${t('planned_avg_day')}: ${numFmt(_dayKcal)} kcal', style: TextStyle(color: Theme.of(context).colorScheme.primary))),
        if (!isTemplate) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(start == null ? t('start_date') : fmtDate(start, currentLocale)),
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: start ?? DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2100));
                  if (d != null) setState(() => start = d);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.event_available),
                label: Text(end == null ? t('end_date_optional') : fmtDate(end, currentLocale)),
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: end ?? DateTime.now().add(const Duration(days: 30)), firstDate: DateTime(2024), lastDate: DateTime(2100));
                  setState(() => end = d);
                },
              ),
            ),
          ]),
        ],
      ]);

  // ---------- meals ----------
  Widget _mealsTab() => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'meal',
          onPressed: () async {
            final m = EMeal(name: '', time: '08:00');
            if (await _editMeal(m)) setState(() => meals.add(m));
          },
          icon: const Icon(Icons.add),
          label: Text(t('add_meal')),
        ),
        body: meals.isEmpty
            ? EmptyState(icon: Icons.restaurant, text: t('no_meals_yet'))
            : ReorderableListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                onReorder: (a, b) => setState(() {
                  if (b > a) b--;
                  meals.insert(b, meals.removeAt(a));
                }),
                children: [
                  for (var i = 0; i < meals.length; i++)
                    Padding(
                      key: ObjectKey(meals[i]),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        onTap: () async {
                          if (await _editMeal(meals[i])) setState(() {});
                        },
                        child: Row(children: [
                          Text(fmtHm(meals[i].time, currentLocale), style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(meals[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('${meals[i].options.length} ${t('options')} · ${numFmt(meals[i].options.first.kcal)} kcal · ${t('remind_before')} ${meals[i].reminder} ${t('min')}', style: Theme.of(context).textTheme.bodySmall),
                              Text(_daysText(meals[i].days), style: Theme.of(context).textTheme.bodySmall),
                            ]),
                          ),
                          IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => meals.removeAt(i))),
                        ]),
                      ),
                    ),
                ],
              ),
      );

  String _daysText(List<int> d) => d.length == 7 ? t('every_day') : weekdays.where(d.contains).map((x) => t('wd_$x')).join('، ');

  Future<bool> _editMeal(EMeal m) async {
    final r = await showAppSheet<bool>(context, title: m.name.isEmpty ? t('add_meal') : m.name, builder: (c) => _MealEditor(meal: m));
    return r == true;
  }

  // ---------- exercises ----------
  Widget _exercisesTab() => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'ex',
          onPressed: () async {
            final ex = await pickExercise(context);
            if (ex == null) return;
            final e = EExercise(ex, sets: ex['defaultSets'], reps: ex['defaultReps'], durationSec: ex['defaultDurationSec'], restSec: ex['defaultRestSec'] ?? 60, time: '17:00');
            if (await _editExercise(e)) setState(() => exercises.add(e));
          },
          icon: const Icon(Icons.add),
          label: Text(t('add_exercise')),
        ),
        body: exercises.isEmpty
            ? EmptyState(icon: Icons.fitness_center, text: t('no_exercises_yet'))
            : ReorderableListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                onReorder: (a, b) => setState(() {
                  if (b > a) b--;
                  exercises.insert(b, exercises.removeAt(a));
                }),
                children: [
                  for (var i = 0; i < exercises.length; i++)
                    Padding(
                      key: ObjectKey(exercises[i]),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        onTap: () async {
                          if (await _editExercise(exercises[i])) setState(() {});
                        },
                        child: Row(children: [
                          Icon(exercises[i].exercise['videoUrl'] != null ? Icons.play_circle : Icons.fitness_center, color: brand),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(exerciseName(exercises[i].exercise), style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                [
                                  if (exercises[i].time != null) fmtHm(exercises[i].time, currentLocale),
                                  if (exercises[i].sets != null) '${exercises[i].sets} ${t('sets')}',
                                  if (exercises[i].reps != null) '${exercises[i].reps} ${t('reps')}',
                                  if (exercises[i].durationSec != null) '${exercises[i].durationSec} ${t('sec')}',
                                ].join(' · '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Text(_daysText(exercises[i].days), style: Theme.of(context).textTheme.bodySmall),
                            ]),
                          ),
                          IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => exercises.removeAt(i))),
                        ]),
                      ),
                    ),
                ],
              ),
      );

  Future<bool> _editExercise(EExercise e) async {
    final r = await showAppSheet<bool>(context, title: exerciseName(e.exercise), builder: (c) => _ExerciseEditor(item: e));
    return r == true;
  }

  // ---------- sleep ----------
  Widget _sleepTab() {
    if (sleep == null) {
      return EmptyState(icon: Icons.bedtime_outlined, text: t('no_sleep_plan'), action: FilledButton.icon(onPressed: () => setState(() => sleep = ESleep()), icon: const Icon(Icons.add), label: Text(t('add_sleep_plan'))));
    }
    final s = sleep!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.bedtime),
            title: Text(t('bedtime')),
            trailing: Text(fmtHm(s.bed, currentLocale), style: const TextStyle(fontWeight: FontWeight.w800)),
            onTap: () async {
              final v = await showTimePicker(context: context, initialTime: tod(s.bed));
              if (v != null) setState(() => s.bed = hm(v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.wb_sunny),
            title: Text(t('wake')),
            trailing: Text(fmtHm(s.wake, currentLocale), style: const TextStyle(fontWeight: FontWeight.w800)),
            onTap: () async {
              final v = await showTimePicker(context: context, initialTime: tod(s.wake));
              if (v != null) setState(() => s.wake = hm(v));
            },
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(t('remind_before')),
            trailing: DropdownButton<int>(value: s.reminder, underline: const SizedBox.shrink(), items: [0, 15, 30, 45, 60].map((m) => DropdownMenuItem(value: m, child: Text('$m ${t('min')}'))).toList(), onChanged: (v) => setState(() => s.reminder = v!)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      TextFormField(initialValue: s.notes, maxLines: 4, onChanged: (v) => s.notes = v, decoration: InputDecoration(labelText: t('sleep_tips'))),
      const SizedBox(height: 12),
      TextButton.icon(onPressed: () => setState(() => sleep = null), icon: const Icon(Icons.delete_outline, color: badColor), label: Text(t('remove_sleep_plan'), style: const TextStyle(color: badColor))),
    ]);
  }
}

class DaysSelector extends StatelessWidget {
  final List<int> days;
  final ValueChanged<List<int>> onChanged;
  const DaysSelector({super.key, required this.days, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 4, runSpacing: 4, children: [
      ActionChip(label: Text(t('every_day')), onPressed: () => onChanged([1, 2, 3, 4, 5, 6, 7])),
      ...weekdays.map((d) => FilterChip(
            label: Text(t('wd_$d')),
            selected: days.contains(d),
            onSelected: (v) {
              final n = [...days];
              v ? n.add(d) : n.remove(d);
              if (n.isNotEmpty) onChanged(n..sort());
            },
          )),
    ]);
  }
}

class _MealEditor extends StatefulWidget {
  final EMeal meal;
  const _MealEditor({required this.meal});
  @override
  State<_MealEditor> createState() => _MealEditorState();
}

class _MealEditorState extends State<_MealEditor> {
  late final name = TextEditingController(text: widget.meal.name);
  late final notes = TextEditingController(text: widget.meal.notes);
  late String time = widget.meal.time;
  late int reminder = widget.meal.reminder;
  late List<int> days = [...widget.meal.days];
  late List<EOption> options = widget.meal.options.map((o) => EOption(label: o.label, items: o.items.map((i) => EItem(i.food, i.qty)).toList())).toList();

  static const presets = ['meal_breakfast', 'meal_snack', 'meal_lunch', 'meal_dinner', 'meal_pre_workout', 'meal_post_workout'];

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Wrap(spacing: 6, runSpacing: 6, children: presets.map((p) => ActionChip(label: Text(t(p)), onPressed: () => setState(() => name.text = t(p)))).toList()),
      const SizedBox(height: 10),
      TextField(controller: name, decoration: InputDecoration(labelText: t('meal_name'))),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text(fmtHm(time, currentLocale)),
            onPressed: () async {
              final v = await showTimePicker(context: context, initialTime: tod(time));
              if (v != null) setState(() => time = hm(v));
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: reminder,
            decoration: InputDecoration(labelText: t('remind_before'), isDense: true),
            items: [0, 10, 15, 30, 45, 60, 90].map((m) => DropdownMenuItem(value: m, child: Text('$m ${t('min')}'))).toList(),
            onChanged: (v) => setState(() => reminder = v!),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      DaysSelector(days: days, onChanged: (d) => setState(() => days = d)),
      const SizedBox(height: 10),
      for (var oi = 0; oi < options.length; oi++) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            Expanded(child: Text(oi == 0 ? t('main_option') : '${t('alternative')} $oi', style: const TextStyle(fontWeight: FontWeight.w800, color: brand))),
            Text('${numFmt(options[oi].kcal)} kcal'),
            if (oi > 0) IconButton(onPressed: () => setState(() => options.removeAt(oi)), icon: const Icon(Icons.close)),
          ]),
        ),
        ...options[oi].items.asMap().entries.map((e) => Row(children: [
              Expanded(child: Text(foodName(e.value.food))),
              SizedBox(
                width: 110,
                child: TextFormField(
                  initialValue: numFmt(e.value.qty, digits: e.value.qty % 1 == 0 ? 0 : 1),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(isDense: true, suffixText: t('unit_${e.value.food['unit']}')),
                  onChanged: (v) => setState(() => e.value.qty = double.tryParse(v) ?? e.value.qty),
                ),
              ),
              SizedBox(width: 64, child: Text(numFmt(e.value.kcal), textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall)),
              IconButton(onPressed: () => setState(() => options[oi].items.removeAt(e.key)), icon: const Icon(Icons.remove_circle_outline, size: 20)),
            ])),
        TextButton.icon(
          onPressed: () async {
            final f = await pickFoodAdmin(context);
            if (f != null) setState(() => options[oi].items.add(EItem(f, ((f['unitAmount'] as num?) ?? 1).toDouble())));
          },
          icon: const Icon(Icons.add),
          label: Text(t('add_food')),
        ),
      ],
      OutlinedButton.icon(onPressed: () => setState(() => options.add(EOption())), icon: const Icon(Icons.swap_horiz), label: Text(t('add_alternative'))),
      const SizedBox(height: 10),
      TextField(controller: notes, maxLines: 2, decoration: InputDecoration(labelText: t('notes_preparation'))),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (name.text.trim().isEmpty) return toast(context, t('meal_name_required'), error: true);
          final m = widget.meal;
          m
            ..name = name.text.trim()
            ..time = time
            ..reminder = reminder
            ..days = days
            ..notes = notes.text.trim()
            ..options = options.where((o) => o.items.isNotEmpty || options.length == 1).toList();
          if (m.options.isEmpty) m.options = [EOption()];
          Navigator.pop(context, true);
        },
        child: Text(t('done')),
      ),
    ]);
  }
}

class _ExerciseEditor extends StatefulWidget {
  final EExercise item;
  const _ExerciseEditor({required this.item});
  @override
  State<_ExerciseEditor> createState() => _ExerciseEditorState();
}

class _ExerciseEditorState extends State<_ExerciseEditor> {
  late String? time = widget.item.time;
  late int reminder = widget.item.reminder;
  late List<int> days = [...widget.item.days];
  late final sets = TextEditingController(text: widget.item.sets?.toString() ?? '');
  late final reps = TextEditingController(text: widget.item.reps?.toString() ?? '');
  late final dur = TextEditingController(text: widget.item.durationSec?.toString() ?? '');
  late final rest = TextEditingController(text: widget.item.restSec?.toString() ?? '');
  late final notes = TextEditingController(text: widget.item.notes);

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text(time == null ? t('any_time') : fmtHm(time, currentLocale)),
            onPressed: () async {
              final v = await showTimePicker(context: context, initialTime: tod(time ?? '17:00'));
              setState(() => time = v == null ? null : hm(v));
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: reminder,
            decoration: InputDecoration(labelText: t('remind_before'), isDense: true),
            items: [0, 10, 15, 30, 60].map((m) => DropdownMenuItem(value: m, child: Text('$m ${t('min')}'))).toList(),
            onChanged: (v) => setState(() => reminder = v!),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      DaysSelector(days: days, onChanged: (d) => setState(() => days = d)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: sets, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('sets')))),
        const SizedBox(width: 8),
        Expanded(child: TextField(controller: reps, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('reps')))),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: TextField(controller: dur, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('duration'), suffixText: t('sec')))),
        const SizedBox(width: 8),
        Expanded(child: TextField(controller: rest, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('rest'), suffixText: t('sec')))),
      ]),
      const SizedBox(height: 8),
      TextField(controller: notes, maxLines: 2, decoration: InputDecoration(labelText: t('coach_notes'))),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          widget.item
            ..time = time
            ..reminder = reminder
            ..days = days
            ..sets = int.tryParse(sets.text)
            ..reps = int.tryParse(reps.text)
            ..durationSec = int.tryParse(dur.text)
            ..restSec = int.tryParse(rest.text)
            ..notes = notes.text.trim();
          Navigator.pop(context, true);
        },
        child: Text(t('done')),
      ),
    ]);
  }
}
