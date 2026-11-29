import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/socket.dart';
import '../../core/widgets.dart';
import '../common/files.dart';
import '../common/providers.dart';

/// Realtime chat. Users chat with the coach; the admin passes [userId] to open a client's conversation.
class ChatScreen extends ConsumerStatefulWidget {
  final String? userId;
  final String? title;
  const ChatScreen({super.key, this.userId, this.title});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final List<Json> messages = [];
  final input = TextEditingController();
  final scroll = ScrollController();
  StreamSubscription? sub;
  bool loading = true, loadingMore = false, hasMore = true, typing = false, online = false;
  double? uploadProgress;
  Timer? typingTimer;
  DateTime lastTypingSent = DateTime(2000);

  bool get isAdmin => ref.read(sessionProvider).isAdmin;
  String get convoId => widget.userId ?? ref.read(sessionProvider).userId;
  String get base => isAdmin ? '/admin/chats/${widget.userId}' : '/chat';

  @override
  void initState() {
    super.initState();
    _load();
    final rt = ref.read(realtimeProvider);
    sub = rt.events.listen((e) {
      if (!mounted) return;
      final d = e.data;
      switch (e.name) {
        case 'message':
          if (d['userId'] != convoId) return;
          if (messages.any((m) => m['id'] == d['id'])) return;
          setState(() {
            messages.add(Map<String, dynamic>.from(d));
            typing = false;
          });
          _markRead();
          _toBottom();
        case 'message_deleted':
          setState(() => messages.removeWhere((m) => m['id'] == d['id']));
        case 'typing':
          if (d['userId'] != convoId) return;
          if ((isAdmin && d['from'] == 'user') || (!isAdmin && d['from'] == 'admin')) {
            setState(() => typing = true);
            typingTimer?.cancel();
            typingTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => typing = false) : null);
          }
        case 'read':
          if (d['userId'] != convoId) return;
          final byOther = isAdmin ? d['by'] == 'user' : d['by'] == 'admin';
          if (byOther) {
            setState(() {
              for (final m in messages) {
                if (m['senderId'] == ref.read(sessionProvider).userId) m['readAt'] ??= d['at'];
              }
            });
          }
        case 'presence':
          if (d['userId'] == convoId) setState(() => online = d['online'] == true);
        case 'connected':
          _load();
      }
    });
    scroll.addListener(() {
      if (scroll.position.pixels >= scroll.position.maxScrollExtent - 100) _loadMore();
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    typingTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(apiProvider).get('$base/messages', query: {'limit': 50});
      if (!mounted) return;
      setState(() {
        messages
          ..clear()
          ..addAll((r['items'] as List).cast<Json>());
        online = r['online'] == true;
        hasMore = (r['items'] as List).length == 50;
        loading = false;
      });
      _markRead();
    } catch (e) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (loadingMore || !hasMore || messages.isEmpty) return;
    loadingMore = true;
    try {
      final r = await ref.read(apiProvider).get('$base/messages', query: {'limit': 50, 'before': messages.first['createdAt']});
      final items = (r['items'] as List).cast<Json>();
      if (mounted) setState(() {
        messages.insertAll(0, items);
        hasMore = items.length == 50;
      });
    } catch (_) {}
    loadingMore = false;
  }

  void _markRead() {
    ref.read(apiProvider).post('$base/read').then((_) => ref.invalidate(unreadChatProvider)).catchError((_) {});
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  Future<void> _send({List<MultipartFile> files = const []}) async {
    final text = input.text.trim();
    if (text.isEmpty && files.isEmpty) return;
    input.clear();
    try {
      final api = ref.read(apiProvider);
      Json m;
      if (files.isEmpty) {
        m = await api.post('$base/messages', {'text': text});
      } else {
        setState(() => uploadProgress = 0);
        m = await api.upload('$base/messages', fields: {'text': text}, files: {'file': files}, onProgress: (p) => mounted ? setState(() => uploadProgress = p) : null);
      }
      if (mounted && !messages.any((x) => x['id'] == m['id'])) setState(() => messages.add(m));
      _toBottom();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
      if (text.isNotEmpty) input.text = text;
    } finally {
      if (mounted) setState(() => uploadProgress = null);
    }
  }

  void _onTyping(String _) {
    if (DateTime.now().difference(lastTypingSent).inSeconds < 2) return;
    lastTypingSent = DateTime.now();
    ref.read(realtimeProvider).emit('typing', {'userId': convoId});
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).userId;
    final cs = Theme.of(context).colorScheme;
    final title = widget.title ?? t('chat_with_coach');
    return Scaffold(
      appBar: AppBar(
        title: Column(children: [
          Text(title),
          if (typing) Text(t('typing'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.primary)) else if (isAdmin && online) Text(t('online'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : messages.isEmpty
                  ? EmptyState(icon: Icons.forum_outlined, text: t('start_conversation'))
                  : ListView.builder(
                      controller: scroll,
                      reverse: true,
                      padding: const EdgeInsets.all(12),
                      itemCount: messages.length,
                      itemBuilder: (c, i) {
                        final m = messages[messages.length - 1 - i];
                        final mine = m['senderId'] == me;
                        final prev = i + 1 < messages.length ? messages[messages.length - 2 - i] : null;
                        final showDate = prev == null || (prev['createdAt'] as String).substring(0, 10) != (m['createdAt'] as String).substring(0, 10);
                        return Column(children: [
                          if (showDate) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(fmtDate(m['createdAt'], currentLocale), style: Theme.of(context).textTheme.bodySmall)),
                          _Bubble(m: m, mine: mine, onDelete: isAdmin && mine ? () => ref.read(apiProvider).delete('/admin/chats/messages/${m['id']}').then((_) => setState(() => messages.remove(m))) : null),
                        ]);
                      },
                    ),
        ),
        if (uploadProgress != null) LinearProgressIndicator(value: uploadProgress),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Row(children: [
              IconButton(
                icon: const Icon(Icons.attach_file),
                onPressed: () async {
                  final f = await pickAttachments(context);
                  if (f.isNotEmpty) _send(files: f);
                },
              ),
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 5,
                  onChanged: _onTyping,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(hintText: t('type_message'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none), filled: true),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(onPressed: () => _send(), icon: const Icon(Icons.send_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends ConsumerWidget {
  final Json m;
  final bool mine;
  final VoidCallback? onDelete;
  const _Bubble({required this.m, required this.mine, this.onDelete});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final bg = mine ? cs.primary : cs.surfaceContainerHighest;
    final fg = mine ? cs.onPrimary : cs.onSurface;
    final type = m['fileType'];
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onDelete == null
            ? null
            : () async {
                if (await confirm(context, t('delete_message_q'), danger: true)) onDelete!();
              },
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(mine ? 16 : 4),
              bottomEnd: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m['fileUrl'] != null)
              type == 'image'
                  ? GestureDetector(onTap: () => openImage(context, m['fileUrl']), child: NetImage(m['fileUrl'], height: 200, width: 240, radius: BorderRadius.circular(10)))
                  : InkWell(
                      onTap: () => openRemoteFile(context, ref, m['fileUrl'], type),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(fileIcon(type), color: fg),
                        const SizedBox(width: 6),
                        Flexible(child: Text(m['fileName'] ?? t('file'), style: TextStyle(color: fg, decoration: TextDecoration.underline), overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
            if ((m['text'] ?? '').toString().isNotEmpty) Padding(padding: EdgeInsets.only(top: m['fileUrl'] != null ? 6 : 0), child: Text(m['text'], style: TextStyle(color: fg, fontSize: 15))),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(fmtTime(m['createdAt'], currentLocale), style: TextStyle(color: fg.withValues(alpha: .7), fontSize: 11)),
              if (mine) ...[const SizedBox(width: 4), Icon(m['readAt'] != null ? Icons.done_all : Icons.done, size: 14, color: fg.withValues(alpha: .8))],
            ]),
          ]),
        ),
      ),
    );
  }
}
