import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';

/// Searchable dropdown to pick a subscriber by name or phone.
Future<Json?> pickUser(BuildContext context, {String? status}) => showAppSheet<Json>(context, title: t('choose_subscriber'), builder: (c) => _UserPicker(status: status));

class _UserPicker extends ConsumerStatefulWidget {
  final String? status;
  const _UserPicker({this.status});
  @override
  ConsumerState<_UserPicker> createState() => _UserPickerState();
}

class _UserPickerState extends ConsumerState<_UserPicker> {
  List items = [];
  bool loading = true;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/admin/users/search', query: {'q': q, if (widget.status != null) 'status': widget.status});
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
          autofocus: true,
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('search_name_phone')),
          onChanged: (v) {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 300), () => _search(v.trim()));
          },
        ),
      ),
      if (loading) const LinearProgressIndicator(),
      Expanded(
        child: ListView.builder(
          itemCount: items.length,
          itemBuilder: (c, i) {
            final u = items[i] as Json;
            return ListTile(
              leading: Avatar(url: u['avatarUrl'], name: u['name']),
              title: Text(u['name']),
              subtitle: Text(u['phone'], textDirection: TextDirection.ltr, textAlign: TextAlign.start),
              trailing: StatusChip(u['status']),
              onTap: () => Navigator.pop(context, u),
            );
          },
        ),
      ),
    ]);
  }
}
