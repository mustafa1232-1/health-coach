import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/socket.dart';
import '../../core/widgets.dart';
import '../chat/chat_screen.dart';
import '../common/providers.dart';
import 'user_picker.dart';

final _chatsProvider = FutureProvider.autoDispose<List>((ref) async => (await ref.read(apiProvider).get('/admin/chats'))['items'] as List);

class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});
  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  StreamSubscription? sub;
  @override
  void initState() {
    super.initState();
    sub = ref.read(realtimeProvider).events.where((e) => ['message', 'read', 'presence'].contains(e.name)).listen((_) {
      ref.invalidate(_chatsProvider);
      ref.invalidate(unreadChatProvider);
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  void _open(Json u) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(userId: u['id'], title: u['name'])));
    ref.invalidate(_chatsProvider);
    ref.invalidate(unreadChatProvider);
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(_chatsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('chats'))),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final u = await pickUser(context);
          if (u != null) _open(u);
        },
        child: const Icon(Icons.edit_outlined),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(_chatsProvider.future),
        child: AsyncView<List>(
          value: c,
          onRetry: () => ref.invalidate(_chatsProvider),
          builder: (items) => items.isEmpty
              ? ListView(children: [EmptyState(icon: Icons.forum_outlined, text: t('no_chats'))])
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (ctx, i) {
                    final x = items[i] as Json;
                    final u = x['user'] as Json;
                    final m = x['lastMessage'] as Json?;
                    final unread = (x['unread'] as num).toInt();
                    return ListTile(
                      leading: Avatar(url: u['avatarUrl'], name: u['name'], online: x['online'] == true),
                      title: Text(u['name'], style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                      subtitle: Text(m == null ? '' : (m['text'] ?? '📎 ${m['fileName'] ?? ''}'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (m != null) Text(fmtTime(m['createdAt'], currentLocale), style: Theme.of(context).textTheme.bodySmall),
                        if (unread > 0) Badge(label: Text('$unread')),
                      ]),
                      onTap: () => _open(u),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
