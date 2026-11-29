import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/files.dart';
import '../common/providers.dart';

class LabsScreen extends ConsumerWidget {
  const LabsScreen({super.key});

  Future<void> _upload(BuildContext context, WidgetRef ref, Json test) async {
    final files = await pickAttachments(context, multiple: true, allowVideo: false);
    if (files.isEmpty || !context.mounted) return;
    await runAction(context, () => ref.read(apiProvider).upload('/me/lab-tests/${test['id']}/files', fields: {}, files: {'files': files}), success: t('uploaded'));
    ref.invalidate(labTestsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labs = ref.watch(labTestsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('lab_tests'))),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(labTestsProvider.future),
        child: AsyncView<List>(
          value: labs,
          onRetry: () => ref.invalidate(labTestsProvider),
          builder: (items) => items.isEmpty
              ? ListView(children: [EmptyState(icon: Icons.biotech_outlined, text: t('no_lab_tests'))])
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (c, i) {
                    final test = items[i] as Json;
                    final files = (test['files'] as List).cast<Json>();
                    return AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.biotech_outlined),
                          const SizedBox(width: 8),
                          Expanded(child: Text(test['name'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                          StatusChip(test['status']),
                        ]),
                        if ((test['notes'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(test['notes'])),
                        if (test['dueDate'] != null) Text('${t('due')}: ${fmtDate(test['dueDate'], currentLocale)}', style: Theme.of(context).textTheme.bodySmall),
                        if ((test['adminComment'] ?? '').toString().isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
                            child: Text('${t('coach_comment')}: ${test['adminComment']}'),
                          ),
                        if (files.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: files
                                .map((f) => InputChip(
                                      avatar: Icon(fileIcon(f['fileType']), size: 18),
                                      label: Text(f['fileName'] ?? t('file'), overflow: TextOverflow.ellipsis),
                                      onPressed: () => openRemoteFile(context, ref, f['url'], f['fileType']),
                                      onDeleted: test['status'] == 'REVIEWED'
                                          ? null
                                          : () async {
                                              await runAction(context, () => ref.read(apiProvider).delete('/me/lab-tests/${test['id']}/files/${f['id']}'));
                                              ref.invalidate(labTestsProvider);
                                            },
                                    ))
                                .toList(),
                          ),
                        ],
                        if (test['status'] != 'REVIEWED')
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(onPressed: () => _upload(context, ref, test), icon: const Icon(Icons.upload_file), label: Text(t('upload_result'))),
                          ),
                      ]),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
