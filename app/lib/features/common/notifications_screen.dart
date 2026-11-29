import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/widgets.dart';
import 'providers.dart';

IconData notifIcon(String? type) => switch (type) {
      'reminder_meal' => Icons.restaurant,
      'reminder_exercise' => Icons.fitness_center,
      'reminder_sleep' => Icons.bedtime,
      'water' => Icons.water_drop,
      'lab' => Icons.biotech,
      'chat' => Icons.chat_bubble,
      'activation' || 'subscription' => Icons.card_membership,
      'course' => Icons.event_note,
      'signup' => Icons.person_add,
      'broadcast' => Icons.campaign,
      'report' => Icons.summarize,
      _ => Icons.notifications,
    };

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () async {
      try {
        await ref.read(apiProvider).post('/me/notifications/read-all');
        ref.invalidate(notificationsProvider);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = ref.watch(notificationsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('notifications'))),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(notificationsProvider.future),
        child: AsyncView<Json>(
          value: n,
          onRetry: () => ref.invalidate(notificationsProvider),
          builder: (d) {
            final items = (d['items'] as List).cast<Json>();
            if (items.isEmpty) return ListView(children: [EmptyState(icon: Icons.notifications_off_outlined, text: t('no_notifications'))]);
            return ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (c, i) {
                final x = items[i];
                final unread = x['readAt'] == null;
                return ListTile(
                  tileColor: unread ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .25) : null,
                  leading: CircleAvatar(child: Icon(notifIcon(x['type']), size: 20)),
                  title: Text(x['title'], style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w500)),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x['body']), Text(fmtDateTime(x['createdAt'], currentLocale), style: Theme.of(context).textTheme.bodySmall)]),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
