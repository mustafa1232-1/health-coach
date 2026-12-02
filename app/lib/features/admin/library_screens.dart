import 'dart:async';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import '../user/exercise_screen.dart' show VideoBox, isDirectVideo;
import '../user/today_screen.dart' show foodName, exerciseName;

// ================= Foods =================
class FoodsScreen extends ConsumerStatefulWidget {
  const FoodsScreen({super.key});
  @override
  ConsumerState<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends ConsumerState<FoodsScreen> {
  List items = [];
  String q = '';
  bool loading = true;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(apiProvider).get('/admin/foods', query: {'q': q});
      if (mounted) setState(() => items = r['items'] as List);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Json>>{};
    for (final f in items.cast<Json>()) {
      groups.putIfAbsent((f['category'] ?? t('other')).toString(), () => []).add(f);
    }
    return Scaffold(
      appBar: AppBar(title: Text('${t('food_library')} (${items.length})')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          if (await showFoodForm(context, ref) != null) _load();
        },
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search'), isDense: true),
            onChanged: (v) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 300), () {
                q = v.trim();
                _load();
              });
            },
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: groups.entries
                      .expand((g) => [
                            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text(g.key, style: const TextStyle(fontWeight: FontWeight.w800))),
                            ...g.value.map((f) => ListTile(
                                  leading: (f['imageUrl'] ?? '').toString().isEmpty ? const CircleAvatar(child: Icon(Icons.restaurant, size: 18)) : NetImage(f['imageUrl'], width: 44, height: 44, radius: BorderRadius.circular(10)),
                                  title: Text(foodName(f), style: TextStyle(decoration: f['isActive'] == false ? TextDecoration.lineThrough : null)),
                                  subtitle: Text('${ltr('${numFmt(f['calories'])} kcal / ${numFmt(f['unitAmount'], digits: (f['unitAmount'] as num) % 1 == 0 ? 0 : 1)} ${t('unit_${f['unit']}')}')} · P ${f['protein']} · C ${f['carbs']} · F ${f['fat']}'),
                                  onTap: () async {
                                    if (await showFoodForm(context, ref, food: f) != null) _load();
                                  },
                                )),
                          ])
                      .toList(),
                ),
        ),
      ]),
    );
  }
}

Future<Json?> showFoodForm(BuildContext context, WidgetRef ref, {Json? food}) => showAppSheet<Json>(context, title: food == null ? t('add_food') : t('edit_food'), builder: (c) => _FoodForm(food: food));

class _FoodForm extends ConsumerStatefulWidget {
  final Json? food;
  const _FoodForm({this.food});
  @override
  ConsumerState<_FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends ConsumerState<_FoodForm> {
  late final f = widget.food ?? {};
  late final c = {
    for (final k in ['name', 'nameEn', 'category']) k: TextEditingController(text: (f[k] ?? '').toString()),
    for (final k in ['unitAmount', 'calories', 'protein', 'carbs', 'fat']) k: TextEditingController(text: f[k] == null ? (k == 'unitAmount' ? '1' : '') : numFmt(f[k], digits: (f[k] as num) % 1 == 0 ? 0 : 1)),
  };
  late String unit = f['unit'] ?? 'piece';
  XFile? image;
  bool busy = false;

  Future<void> _save() async {
    if (c['name']!.text.trim().isEmpty || num.tryParse(c['calories']!.text) == null) return toast(context, t('name_calories_required'), error: true);
    setState(() => busy = true);
    final fields = {
      for (final k in ['name', 'nameEn', 'category']) k: c[k]!.text.trim(),
      for (final k in ['unitAmount', 'calories', 'protein', 'carbs', 'fat']) k: c[k]!.text.trim().isEmpty ? '0' : c[k]!.text.trim(),
      'unit': unit,
    };
    final files = image == null ? <String, List<MultipartFile>>{} : {'image': [await MultipartFile.fromFile(image!.path, filename: image!.name)]};
    final api = ref.read(apiProvider);
    if (!mounted) return;
    final r = await runAction(context, () => widget.food == null ? api.upload('/admin/foods', fields: fields, files: files) : api.upload('/admin/foods/${f['id']}', fields: fields, files: files, method: 'PUT'), success: t('saved'));
    if (!mounted) return;
    setState(() => busy = false);
    if (r != null) Navigator.pop(context, r as Json);
  }

  @override
  Widget build(BuildContext context) {
    Widget tf(String k, String label, {TextInputType? type}) => Expanded(child: TextField(controller: c[k], keyboardType: type, decoration: InputDecoration(labelText: label)));
    const n = TextInputType.numberWithOptions(decimal: true);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Row(children: [tf('name', t('name_ar'))]),
      const SizedBox(height: 10),
      Row(children: [tf('nameEn', t('name_en')), const SizedBox(width: 8), tf('category', t('category'))]),
      const SizedBox(height: 10),
      Row(children: [
        tf('unitAmount', t('per_amount'), type: n),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: unit,
            decoration: InputDecoration(labelText: t('unit')),
            items: units.map((u) => DropdownMenuItem(value: u, child: Text(t('unit_$u')))).toList(),
            onChanged: (v) => setState(() => unit = v!),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      Row(children: [tf('calories', 'kcal', type: n), const SizedBox(width: 8), tf('protein', '${t('protein')} g', type: n)]),
      const SizedBox(height: 10),
      Row(children: [tf('carbs', '${t('carbs')} g', type: n), const SizedBox(width: 8), tf('fat', '${t('fat')} g', type: n)]),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () async {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000, imageQuality: 85);
          if (x != null) setState(() => image = x);
        },
        icon: const Icon(Icons.image_outlined),
        label: Text(image != null ? image!.name : t('image_optional')),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: busy ? null : _save, child: Text(t('save'))),
      if (widget.food != null) ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            if (!await confirm(context, t('delete_q'), danger: true)) return;
            if (!context.mounted) return;
            final r = await runAction(context, () => ref.read(apiProvider).delete('/admin/foods/${f['id']}'));
            if (r != null && context.mounted) Navigator.pop(context, f);
          },
          child: Text(t('delete'), style: const TextStyle(color: Colors.red)),
        ),
      ],
    ]);
  }
}

// ================= Exercises =================
class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key});
  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends ConsumerState<ExercisesScreen> {
  List items = [];
  String q = '';
  bool loading = true;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(apiProvider).get('/admin/exercises', query: {'q': q});
      if (mounted) setState(() => items = r['items'] as List);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${t('exercise_library')} (${items.length})')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          if (await showExerciseForm(context, ref) != null) _load();
        },
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search'), isDense: true),
            onChanged: (v) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 300), () {
                q = v.trim();
                _load();
              });
            },
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final e = items[i] as Json;
                    return ListTile(
                      leading: CircleAvatar(child: Icon(e['videoUrl'] != null ? Icons.play_arrow : Icons.fitness_center)),
                      title: Text(exerciseName(e), style: TextStyle(decoration: e['isActive'] == false ? TextDecoration.lineThrough : null)),
                      subtitle: Text([e['muscleGroup'], e['equipment']].where((x) => x != null).join(' · ')),
                      trailing: e['videoUrl'] == null ? Text(t('no_video'), style: Theme.of(context).textTheme.bodySmall) : const Icon(Icons.videocam, size: 18),
                      onTap: () async {
                        if (await showExerciseForm(context, ref, exercise: e) != null) _load();
                      },
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

Future<Json?> showExerciseForm(BuildContext context, WidgetRef ref, {Json? exercise}) => showAppSheet<Json>(context, title: exercise == null ? t('add_exercise') : t('edit_exercise'), builder: (c) => _ExerciseForm(ex: exercise));

class _ExerciseForm extends ConsumerStatefulWidget {
  final Json? ex;
  const _ExerciseForm({this.ex});
  @override
  ConsumerState<_ExerciseForm> createState() => _ExerciseFormState();
}

class _ExerciseFormState extends ConsumerState<_ExerciseForm> {
  late final e = widget.ex ?? {};
  late final c = {
    for (final k in ['name', 'nameEn', 'description', 'muscleGroup', 'equipment', 'defaultSets', 'defaultReps', 'defaultDurationSec', 'defaultRestSec', 'caloriesPerMin']) k: TextEditingController(text: (e[k] ?? '').toString()),
    'videoLink': TextEditingController(text: (e['videoUrl'] ?? '').toString().contains('/api/files/') ? '' : (e['videoUrl'] ?? '').toString()),
  };
  PlatformFile? video;
  XFile? thumb;
  double? progress;

  Future<void> _save() async {
    if (c['name']!.text.trim().isEmpty) return toast(context, t('name_required'), error: true);
    final fields = <String, dynamic>{
      for (final k in ['name', 'nameEn', 'description', 'muscleGroup', 'equipment', 'defaultSets', 'defaultReps', 'defaultDurationSec', 'defaultRestSec', 'caloriesPerMin']) k: c[k]!.text.trim(),
      if (video == null && c['videoLink']!.text.trim().isNotEmpty) 'videoUrl': c['videoLink']!.text.trim(),
    };
    final files = <String, List<MultipartFile>>{
      if (video?.path != null) 'video': [await MultipartFile.fromFile(video!.path!, filename: video!.name)],
      if (thumb != null) 'thumbnail': [await MultipartFile.fromFile(thumb!.path, filename: thumb!.name)],
    };
    setState(() => progress = 0);
    final api = ref.read(apiProvider);
    if (!mounted) return;
    final r = await runAction(
      context,
      () => e['id'] == null
          ? api.upload('/admin/exercises', fields: fields, files: files, onProgress: (p) => mounted ? setState(() => progress = p) : null)
          : api.upload('/admin/exercises/${e['id']}', fields: fields, files: files, method: 'PUT', onProgress: (p) => mounted ? setState(() => progress = p) : null),
      success: t('saved'),
    );
    if (!mounted) return;
    setState(() => progress = null);
    if (r != null) Navigator.pop(context, r as Json);
  }

  @override
  Widget build(BuildContext context) {
    Widget tf(String k, String label, {TextInputType? type, int lines = 1}) => Expanded(child: TextField(controller: c[k], keyboardType: type, maxLines: lines, decoration: InputDecoration(labelText: label)));
    final existingVideo = (e['videoUrl'] ?? '').toString();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      if (existingVideo.isNotEmpty && isDirectVideo(existingVideo) && video == null) ...[ClipRRect(borderRadius: BorderRadius.circular(12), child: VideoBox(url: existingVideo)), const SizedBox(height: 12)],
      Row(children: [tf('name', t('name_ar'))]),
      const SizedBox(height: 10),
      Row(children: [tf('nameEn', t('name_en'))]),
      const SizedBox(height: 10),
      Row(children: [tf('description', t('how_to'), lines: 3)]),
      const SizedBox(height: 10),
      Row(children: [tf('muscleGroup', t('muscle_group')), const SizedBox(width: 8), tf('equipment', t('equipment'))]),
      const SizedBox(height: 10),
      Row(children: [tf('defaultSets', t('sets'), type: TextInputType.number), const SizedBox(width: 8), tf('defaultReps', t('reps'), type: TextInputType.number)]),
      const SizedBox(height: 10),
      Row(children: [tf('defaultDurationSec', '${t('duration')} (${t('sec')})', type: TextInputType.number), const SizedBox(width: 8), tf('defaultRestSec', '${t('rest')} (${t('sec')})', type: TextInputType.number)]),
      const SizedBox(height: 16),
      Text(t('demo_video'), style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () async {
          final r = await FilePicker.pickFiles(type: FileType.video);
          if (r.isNotEmpty) setState(() => video = r.first);
        },
        icon: const Icon(Icons.video_file_outlined),
        label: Text(video?.name ?? t('upload_video')),
      ),
      const SizedBox(height: 6),
      Row(children: [tf('videoLink', t('or_video_link'), type: TextInputType.url)]),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () async {
          final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 80);
          if (x != null) setState(() => thumb = x);
        },
        icon: const Icon(Icons.image_outlined),
        label: Text(thumb?.name ?? t('thumbnail_optional')),
      ),
      const SizedBox(height: 16),
      if (progress != null) ...[LinearProgressIndicator(value: progress), const SizedBox(height: 8)],
      FilledButton(onPressed: progress != null ? null : _save, child: Text(t('save'))),
      if (e['id'] != null)
        TextButton(
          onPressed: () async {
            if (!await confirm(context, t('delete_q'), danger: true)) return;
            if (!context.mounted) return;
            final r = await runAction(context, () => ref.read(apiProvider).delete('/admin/exercises/${e['id']}'));
            if (r != null && context.mounted) Navigator.pop(context, e);
          },
          child: Text(t('delete'), style: const TextStyle(color: Colors.red)),
        ),
    ]);
  }
}
