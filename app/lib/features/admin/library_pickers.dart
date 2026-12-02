import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../user/today_screen.dart' show foodName, exerciseName;
import 'library_screens.dart';

Future<Json?> pickFoodAdmin(BuildContext context) => showAppSheet<Json>(context, title: t('choose_food'), builder: (c) => const _Picker(kind: 'foods'));
Future<Json?> pickExercise(BuildContext context) => showAppSheet<Json>(context, title: t('choose_exercise'), builder: (c) => const _Picker(kind: 'exercises'));

class _Picker extends ConsumerStatefulWidget {
  final String kind;
  const _Picker({required this.kind});
  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  List items = [];
  bool loading = true;
  String q = '';
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/admin/${widget.kind}', query: {'q': q});
      if (mounted) setState(() => items = (r['items'] as List).where((x) => x['isActive'] != false).toList());
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final foods = widget.kind == 'foods';
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search')),
              onChanged: (v) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 300), () {
                  q = v.trim();
                  _load();
                });
              },
            ),
          ),
          IconButton.filledTonal(
            tooltip: t('add_new'),
            onPressed: () async {
              final created = foods ? await showFoodForm(context, ref) : await showExerciseForm(context, ref);
              if (created != null && context.mounted) Navigator.pop(context, created);
            },
            icon: const Icon(Icons.add),
          ),
        ]),
      ),
      if (loading) const LinearProgressIndicator(),
      Expanded(
        child: ListView.builder(
          itemCount: items.length,
          itemBuilder: (c, i) {
            final x = items[i] as Json;
            return ListTile(
              leading: foods ? null : Icon(x['videoUrl'] != null ? Icons.play_circle : Icons.fitness_center),
              title: Text(foods ? foodName(x) : exerciseName(x)),
              subtitle: Text(foods
                  ? '${ltr('${numFmt(x['calories'])} kcal / ${numFmt(x['unitAmount'], digits: (x['unitAmount'] as num) % 1 == 0 ? 0 : 1)} ${t('unit_${x['unit']}')}')} · ${x['category'] ?? ''}'
                  : '${x['muscleGroup'] ?? ''} ${x['equipment'] != null ? '· ${x['equipment']}' : ''}'),
              onTap: () => Navigator.pop(context, x),
            );
          },
        ),
      ),
    ]);
  }
}
