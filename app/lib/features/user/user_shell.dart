import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n.dart';
import '../chat/chat_screen.dart';
import '../common/providers.dart';
import 'today_screen.dart';
import 'program_screen.dart';
import 'progress_screen.dart';
import 'more_screen.dart';

class UserShell extends ConsumerStatefulWidget {
  const UserShell({super.key});
  @override
  ConsumerState<UserShell> createState() => _UserShellState();
}

class _UserShellState extends ConsumerState<UserShell> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadChatProvider).value ?? 0;
    final pages = [const TodayScreen(), const ProgramScreen(), const ProgressScreen(), const ChatScreen(), const MoreScreen()];
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.today_outlined), selectedIcon: const Icon(Icons.today), label: t('tab_today')),
          NavigationDestination(icon: const Icon(Icons.event_note_outlined), selectedIcon: const Icon(Icons.event_note), label: t('tab_program')),
          NavigationDestination(icon: const Icon(Icons.insights_outlined), selectedIcon: const Icon(Icons.insights), label: t('tab_progress')),
          NavigationDestination(icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.chat_bubble_outline)), selectedIcon: const Icon(Icons.chat_bubble), label: t('tab_chat')),
          NavigationDestination(icon: const Icon(Icons.menu), label: t('tab_more')),
        ],
      ),
    );
  }
}
