import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import 'course_editor_screen.dart';
import 'user_picker.dart';

final _coursesProvider = FutureProvider.autoDispose.family<List, bool>((ref, template) async => (await ref.read(apiProvider).get('/admin/courses', query: {'template': '$template'}))['items'] as List);

class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: Text(t('courses')), bottom: TabBar(tabs: [Tab(text: t('subscriber_courses')), Tab(text: t('templates'))])),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () async {
              final isTemplate = DefaultTabController.of(ctx).index == 1;
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseEditorScreen(isTemplate: isTemplate)));
              ref.invalidate(_coursesProvider);
            },
            icon: const Icon(Icons.add),
            label: Text(t('new_course')),
          ),
        ),
        body: const TabBarView(children: [_List(template: false), _List(template: true)]),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  final bool template;
  const _List({required this.template});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(_coursesProvider(template));
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(_coursesProvider(template).future),
      child: AsyncView<List>(
        value: c,
        onRetry: () => ref.invalidate(_coursesProvider(template)),
        builder: (items) => items.isEmpty
            ? ListView(children: [EmptyState(icon: Icons.event_note_outlined, text: template ? t('no_templates') : t('no_courses'))])
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final x = items[i] as Json;
                  return AppCard(
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseEditorScreen(courseId: x['id'], isTemplate: template)));
                      ref.invalidate(_coursesProvider);
                    },
                    child: Row(children: [
                      CircleAvatar(child: Icon(template ? Icons.copy_all : Icons.event_note)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(x['title'], style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (!template && x['user'] != null) Text('${x['user']['name']} · ${x['user']['phone']}', style: Theme.of(context).textTheme.bodySmall),
                          Text('${x['_count']['meals']} ${t('meals')} · ${x['_count']['exercises']} ${t('workouts')}${x['sleep'] != null ? ' · ${t('sleep')}' : ''} · ${fmtDate(x['updatedAt'], currentLocale)}', style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                      if (!template && x['isActive'] == true) const StatusChip('ACTIVE'),
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          final api = ref.read(apiProvider);
                          if (v == 'assign') {
                            final u = await pickUser(context, status: 'ACTIVE');
                            if (u == null || !context.mounted) return;
                            await runAction(context, () => api.post('/admin/courses/${x['id']}/clone', {'userId': u['id'], 'startDate': today()}), success: t('assigned_to').replaceAll('{name}', u['name']));
                          } else if (v == 'template') {
                            await runAction(context, () => api.post('/admin/courses/${x['id']}/clone', {'asTemplate': true, 'title': '${x['title']} (${t('template')})'}), success: t('saved_as_template'));
                          } else if (v == 'delete') {
                            if (!await confirm(context, t('delete_q'), danger: true)) return;
                            await api.delete('/admin/courses/${x['id']}');
                          }
                          ref.invalidate(_coursesProvider);
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'assign', child: Text(t('copy_to_subscriber'))),
                          if (!template) PopupMenuItem(value: 'template', child: Text(t('save_as_template'))),
                          PopupMenuItem(value: 'delete', child: Text(t('delete'))),
                        ],
                      ),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
