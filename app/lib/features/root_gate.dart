import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/push.dart';
import '../core/session.dart';
import '../core/socket.dart';
import '../core/theme.dart';
import 'admin/admin_shell.dart';
import 'auth/login_screen.dart';
import 'common/providers.dart';
import 'user/status_screen.dart';
import 'user/user_shell.dart';

class RootGate extends ConsumerStatefulWidget {
  const RootGate({super.key});
  @override
  ConsumerState<RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<RootGate> with WidgetsBindingObserver {
  StreamSubscription? _sub;
  String? _connectedToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onSession(ref.read(sessionProvider)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ref.read(sessionProvider).loggedIn) {
      ref.read(sessionProvider.notifier).refresh();
      ref.invalidate(notificationsProvider);
    }
  }

  void _onSession(Session s) {
    final rt = ref.read(realtimeProvider);
    if (s.loggedIn && s.token != _connectedToken) {
      _connectedToken = s.token;
      rt.connect(s.token!);
      Push.register(ref.read(apiProvider));
      _sub?.cancel();
      _sub = rt.events.listen(_onEvent);
    } else if (!s.loggedIn && _connectedToken != null) {
      _connectedToken = null;
      _sub?.cancel();
      rt.disconnect();
    }
  }

  void _onEvent(RealtimeEvent e) {
    if (e.name == 'notification') {
      ref.invalidate(notificationsProvider);
      final d = e.data as Map;
      if (!Push.ready) Push.show(d['title']?.toString() ?? '', d['body']?.toString() ?? '');
      // activation / subscription change → refresh the user
      if (['activation', 'subscription'].contains(d['type'])) ref.read(sessionProvider.notifier).refresh();
      if (d['type'] == 'course') ref.invalidate(todayProvider);
    }
    if (e.name == 'message') {
      ref.invalidate(unreadChatProvider);
      final s = ref.read(sessionProvider);
      final m = e.data as Map;
      // admin pushes come from server; show a local banner for users when Firebase isn't set up
      if (!Push.ready && m['senderId'] != s.userId && !s.isAdmin) Push.show('💬', (m['text'] ?? m['fileName'] ?? '').toString());
    }
    if (e.name == 'signup') ref.invalidate(dashboardProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Session>(sessionProvider, (_, s) => _onSession(s));
    final s = ref.watch(sessionProvider);
    if (s.loading) return const Scaffold(body: Center(child: Icon(Icons.favorite_rounded, size: 64, color: brand)));
    if (!s.loggedIn) return const LoginScreen();
    if (s.isAdmin) return const AdminShell();
    if (s.status == 'ACTIVE') return const UserShell();
    return const StatusScreen();
  }
}
