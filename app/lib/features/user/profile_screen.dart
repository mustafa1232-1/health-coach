import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import '../common/providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final Json u = ref.read(sessionProvider).user ?? {};
  late final c = {
    for (final k in ['name', 'address', 'healthConditions', 'allergies', 'medications', 'injuries', 'notes']) k: TextEditingController(text: (u[k] ?? '').toString()),
    'heightCm': TextEditingController(text: (u['heightCm'] ?? '').toString()),
    'targetWeightKg': TextEditingController(text: (u['targetWeightKg'] ?? '').toString()),
  };
  late String? goal = u['goal'];
  late String? activity = u['activityLevel'];
  bool busy = false;

  Future<void> _save() async {
    setState(() => busy = true);
    final body = <String, dynamic>{
      for (final k in ['name', 'address', 'healthConditions', 'allergies', 'medications', 'injuries', 'notes']) k: c[k]!.text.trim(),
      'heightCm': num.tryParse(c['heightCm']!.text),
      'targetWeightKg': num.tryParse(c['targetWeightKg']!.text),
      'goal': goal,
      'activityLevel': activity,
    };
    final r = await runAction(context, () => ref.read(apiProvider).patch('/me', body), success: t('saved'));
    if (r != null) {
      await ref.read(sessionProvider.notifier).refresh();
      ref.invalidate(meProvider);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _avatar() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (x == null || !mounted) return;
    await runAction(context, () async => ref.read(apiProvider).upload('/me/avatar', fields: {}, files: {'file': [await MultipartFile.fromFile(x.path, filename: x.name)]}), success: t('saved'));
    ref.invalidate(meProvider);
    ref.read(sessionProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user ?? {};
    final me = ref.watch(meProvider).value;
    Widget f(String k, String label, {int lines = 1, TextInputType? type}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(controller: c[k], maxLines: lines, keyboardType: type, decoration: InputDecoration(labelText: label)),
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('edit_profile'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: GestureDetector(
            onTap: _avatar,
            child: Stack(children: [
              Avatar(url: me?['user']?['avatarUrl'], name: user['name'] ?? '', radius: 44),
              const PositionedDirectional(end: 0, bottom: 0, child: CircleAvatar(radius: 14, child: Icon(Icons.camera_alt, size: 16))),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        f('name', t('full_name')),
        f('address', t('address')),
        f('heightCm', t('height'), type: TextInputType.number),
        f('targetWeightKg', t('target_weight'), type: TextInputType.number),
        Text(t('goal'), style: Theme.of(context).textTheme.labelLarge),
        Wrap(spacing: 8, children: goals.map((g) => ChoiceChip(label: Text(t('goal_$g')), selected: goal == g, onSelected: (_) => setState(() => goal = g))).toList()),
        const SizedBox(height: 12),
        Text(t('activity_level'), style: Theme.of(context).textTheme.labelLarge),
        Wrap(spacing: 8, children: activityLevels.map((g) => ChoiceChip(label: Text(t('activity_$g')), selected: activity == g, onSelected: (_) => setState(() => activity = g))).toList()),
        const SizedBox(height: 12),
        f('healthConditions', t('health_conditions'), lines: 2),
        f('allergies', t('allergies'), lines: 2),
        f('medications', t('medications'), lines: 2),
        f('injuries', t('injuries'), lines: 2),
        f('notes', t('notes_for_coach'), lines: 3),
        FilledButton(onPressed: busy ? null : _save, child: Text(t('save'))),
      ]),
    );
  }
}
