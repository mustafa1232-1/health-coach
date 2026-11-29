import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n.dart';
import '../common/providers.dart';
import 'dashboard_screen.dart';
import 'users_screen.dart';
import 'courses_screen.dart';
import 'chats_screen.dart';
import 'admin_more_screen.dart';

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});
  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadChatProvider).value ?? 0;
    final pending = (ref.watch(dashboardProvider).value?['users']?['pending'] as num?)?.toInt() ?? 0;
    final pages = [DashboardScreen(onOpenTab: (i) => setState(() => index = i)), const UsersScreen(), const CoursesScreen(), const ChatsScreen(), const AdminMoreScreen()];
    final dests = [
      NavigationDestination(icon: const Icon(Icons.dashboard_outlined), selectedIcon: const Icon(Icons.dashboard), label: t('dashboard')),
      NavigationDestination(icon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), child: const Icon(Icons.people_outline)), selectedIcon: const Icon(Icons.people), label: t('subscribers')),
      NavigationDestination(icon: const Icon(Icons.event_note_outlined), selectedIcon: const Icon(Icons.event_note), label: t('courses')),
      NavigationDestination(icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.chat_bubble_outline)), selectedIcon: const Icon(Icons.chat_bubble), label: t('chats')),
      NavigationDestination(icon: const Icon(Icons.menu), label: t('tab_more')),
    ];
    final wide = MediaQuery.of(context).size.width > 900;
    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: (i) => setState(() => index = i),
            labelType: NavigationRailLabelType.all,
            destinations: dests.map((d) => NavigationRailDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: Text(d.label))).toList(),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: IndexedStack(index: index, children: pages)),
        ]),
      );
    }
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (i) => setState(() => index = i), destinations: dests),
    );
  }
}
