import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/options.dart';
import '../common/providers.dart';
import 'exercise_screen.dart';
import 'today_screen.dart' show foodName, exerciseName, exerciseDose;

String daysLabel(List days) {
  if (days.length == 7) return t('every_day');
  return weekdays.where((d) => days.contains(d)).map((d) => t('wd_$d')).join('، ');
}

/// Read-only view of a course (used by users and in admin preview).
class CourseView extends StatelessWidget {
  final Json course;
  final bool userMode;
  const CourseView({super.key, required this.course, this.userMode = true});

  @override
  Widget build(BuildContext context) {
    final meals = (course['meals'] as List).cast<Json>();
    final exercises = (course['exercises'] as List).cast<Json>();
    final sleep = course['sleep'] as Json?;
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        TabBar(tabs: [
          Tab(icon: const Icon(Icons.restaurant), text: t('food')),
          Tab(icon: const Icon(Icons.fitness_center), text: t('exercise')),
          Tab(icon: const Icon(Icons.bedtime), text: t('sleep')),
        ]),
        Expanded(
          child: TabBarView(children: [
            meals.isEmpty
                ? EmptyState(icon: Icons.restaurant, text: t('nothing_here'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (course['dailyCalorieTarget'] != null)
                      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${t('daily_target')}: ${numFmt(course['dailyCalorieTarget'])} kcal · ${t('water')}: ${numFmt(course['waterTargetMl'])} ml', style: const TextStyle(fontWeight: FontWeight.w600))),
                    ...meals.map((m) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Text(fmtHm(m['time'], currentLocale), style: const TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(width: 10),
                                Expanded(child: Text(m['name'], style: const TextStyle(fontWeight: FontWeight.w700))),
                              ]),
                              Text(daysLabel(m['daysOfWeek']), style: Theme.of(context).textTheme.bodySmall),
                              ...List.generate((m['options'] as List).length, (i) {
                                final o = m['options'][i] as Json;
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${o['label'] ?? (i == 0 ? t('main_option') : '${t('alternative')} $i')} · ${numFmt(o['macros']['calories'])} kcal', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
                                    ...(o['items'] as List).map((it) => Text('• ${foodName(it['food'])} — ${numFmt(it['quantity'], digits: (it['quantity'] as num) % 1 == 0 ? 0 : 1)} ${t('unit_${it['food']['unit']}')}')),
                                  ]),
                                );
                              }),
                              if ((m['notes'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('📝 ${m['notes']}')),
                            ]),
                          ),
                        )),
                  ]),
            exercises.isEmpty
                ? EmptyState(icon: Icons.fitness_center, text: t('nothing_here'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    ...exercises.map((e) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            onTap: userMode ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseScreen(item: e, date: today(), editable: false))) : null,
                            child: Row(children: [
                              Icon(e['exercise']['videoUrl'] != null ? Icons.play_circle_fill : Icons.fitness_center, color: Theme.of(context).colorScheme.primary, size: 32),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(exerciseName(e['exercise']), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text([if (e['time'] != null) fmtHm(e['time'], currentLocale), exerciseDose(e)].where((s) => s.isNotEmpty).join(' · ')),
                                  Text(daysLabel(e['daysOfWeek']), style: Theme.of(context).textTheme.bodySmall),
                                ]),
                              ),
                            ]),
                          ),
                        )),
                  ]),
            sleep == null
                ? EmptyState(icon: Icons.bedtime, text: t('nothing_here'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    AppCard(
                      child: Column(children: [
                        const Icon(Icons.bedtime, size: 48, color: Colors.indigo),
                        const SizedBox(height: 12),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                          Column(children: [Text(t('bedtime')), Text(fmtHm(sleep['bedTime'], currentLocale), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))]),
                          Column(children: [Text(t('wake')), Text(fmtHm(sleep['wakeTime'], currentLocale), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))]),
                        ]),
                        if ((sleep['notes'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(sleep['notes'], textAlign: TextAlign.center)),
                      ]),
                    ),
                  ]),
          ]),
        ),
      ]),
    );
  }
}

class ProgramScreen extends ConsumerWidget {
  const ProgramScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(courseProvider);
    return Scaffold(
      appBar: AppBar(title: Text(c.value?['title'] ?? t('my_program'))),
      body: AsyncView<Json?>(
        value: c,
        onRetry: () => ref.invalidate(courseProvider),
        builder: (course) => course == null ? EmptyState(icon: Icons.hourglass_empty_rounded, text: t('no_course_yet')) : CourseView(course: course),
      ),
    );
  }
}
