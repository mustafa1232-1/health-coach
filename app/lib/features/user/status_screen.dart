import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../chat/chat_screen.dart';
import '../common/notifications_screen.dart';
import '../common/settings_tiles.dart';

/// Shown to users whose account is not active (pending / expired / frozen / stopped / rejected).
class StatusScreen extends ConsumerWidget {
  const StatusScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final status = s.status;
    final (icon, color) = switch (status) {
      'PENDING' => (Icons.hourglass_top_rounded, warnColor),
      'FROZEN' => (Icons.ac_unit_rounded, infoColor),
      'REJECTED' => (Icons.block, badColor),
      _ => (Icons.timer_off_outlined, badColor),
    };
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(icon: const Icon(Icons.notifications_none), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
      ]),
      body: RefreshIndicator(
        onRefresh: () => ref.read(sessionProvider.notifier).refresh(),
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 24),
          Icon(icon, size: 96, color: color),
          const SizedBox(height: 24),
          Text(t('status_title_$status'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Text(t('status_body_$status'), textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
          const SizedBox(height: 32),
          FilledButton.icon(onPressed: () => ref.read(sessionProvider.notifier).refresh(), icon: const Icon(Icons.refresh), label: Text(t('check_again'))),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen())),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(t('chat_with_coach')),
          ),
          const SizedBox(height: 24),
          const SettingsTiles(),
        ]),
      ),
    );
  }
}
