import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';

/// Opens a remote file: images in the viewer, everything else in the browser / system.
void openRemoteFile(BuildContext context, WidgetRef ref, String url, String? type) {
  if (type == 'image') return openImage(context, url);
  launchUrl(Uri.parse(ref.read(apiProvider).authUrl(url)), mode: LaunchMode.externalApplication);
}

/// Lets the user pick a camera photo, gallery image/video or any file.
Future<List<MultipartFile>> pickAttachments(BuildContext context, {bool multiple = false, bool allowVideo = true}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera), title: Text(t('camera')), onTap: () => Navigator.pop(c, 'camera')),
        ListTile(leading: const Icon(Icons.photo_library), title: Text(t('gallery')), onTap: () => Navigator.pop(c, 'gallery')),
        if (allowVideo) ListTile(leading: const Icon(Icons.videocam), title: Text(t('video')), onTap: () => Navigator.pop(c, 'video')),
        ListTile(leading: const Icon(Icons.attach_file), title: Text(t('file')), onTap: () => Navigator.pop(c, 'file')),
      ]),
    ),
  );
  if (choice == null) return [];
  final picker = ImagePicker();
  switch (choice) {
    case 'camera':
      final x = await picker.pickImage(source: ImageSource.camera, maxWidth: 2000, imageQuality: 85);
      return x == null ? [] : [await MultipartFile.fromFile(x.path, filename: x.name)];
    case 'gallery':
      if (multiple) {
        final xs = await picker.pickMultiImage(maxWidth: 2000, imageQuality: 85);
        return Future.wait(xs.map((x) => MultipartFile.fromFile(x.path, filename: x.name)));
      }
      final x = await picker.pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
      return x == null ? [] : [await MultipartFile.fromFile(x.path, filename: x.name)];
    case 'video':
      final x = await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 5));
      return x == null ? [] : [await MultipartFile.fromFile(x.path, filename: x.name)];
    default:
      final r = await FilePicker.pickFiles();
      return Future.wait(r.where((f) => f.path != null).map((f) => MultipartFile.fromFile(f.path!, filename: f.name)));
  }
}

IconData fileIcon(String? type) => switch (type) { 'image' => Icons.image_outlined, 'video' => Icons.videocam_outlined, 'audio' => Icons.audiotrack, _ => Icons.insert_drive_file_outlined };
