import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import '../common/providers.dart';

/// Before / after photos. If [photos] is given (admin view) it is read only.
class PhotosScreen extends ConsumerWidget {
  final List? photos;
  const PhotosScreen({super.key, this.photos});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: Text(t('camera')), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library), title: Text(t('gallery')), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (src == null) return;
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 85);
    if (x == null || !context.mounted) return;
    final pose = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: ['FRONT', 'SIDE', 'BACK'].map((p) => ListTile(title: Text(t('pose_$p')), onTap: () => Navigator.pop(c, p))).toList())),
    );
    if (!context.mounted) return;
    await runAction(context, () async => ref.read(apiProvider).upload('/me/photos', fields: {'pose': pose ?? 'FRONT'}, files: {'file': [await MultipartFile.fromFile(x.path, filename: x.name)]}), success: t('saved'));
    ref.invalidate(photosProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readOnly = photos != null;
    final async = readOnly ? AsyncValue.data(photos!) : ref.watch(photosProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('progress_photos'))),
      floatingActionButton: readOnly ? null : FloatingActionButton(onPressed: () => _add(context, ref), child: const Icon(Icons.add_a_photo_outlined)),
      body: AsyncView<List>(
        value: async,
        builder: (list) {
          if (list.isEmpty) return EmptyState(icon: Icons.photo_camera_back_outlined, text: t('no_photos'));
          final items = list.cast<Json>();
          final first = items.first, last = items.last;
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (items.length > 1) ...[
              Text(t('before_after'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(children: [
                for (final p in [first, last])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(children: [
                        GestureDetector(onTap: () => openImage(context, p['url']), child: NetImage(p['url'], height: 240, radius: BorderRadius.circular(14))),
                        const SizedBox(height: 4),
                        Text(p['date']),
                      ]),
                    ),
                  ),
              ]),
              const SizedBox(height: 20),
            ],
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: items.reversed
                  .map((p) => GestureDetector(
                        onTap: () => openImage(context, p['url']),
                        onLongPress: readOnly
                            ? null
                            : () async {
                                if (await confirm(context, t('delete_photo_q'), danger: true)) {
                                  await ref.read(apiProvider).delete('/me/photos/${p['id']}');
                                  ref.invalidate(photosProvider);
                                }
                              },
                        child: Stack(fit: StackFit.expand, children: [
                          NetImage(p['url'], radius: BorderRadius.circular(10)),
                          PositionedDirectional(
                            bottom: 4,
                            start: 4,
                            child: Container(padding: const EdgeInsets.symmetric(horizontal: 4), color: Colors.black54, child: Text(p['date'], style: const TextStyle(color: Colors.white, fontSize: 10))),
                          ),
                        ]),
                      ))
                  .toList(),
            ),
          ]);
        },
      ),
    );
  }
}
