import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';

class Session {
  final String? token;
  final Json? user;
  final bool loading;
  const Session({this.token, this.user, this.loading = false});

  bool get loggedIn => token != null && user != null;
  bool get isAdmin => user?['role'] == 'ADMIN';
  String get status => user?['status']?.toString() ?? '';
  String get userId => user?['id']?.toString() ?? '';
}

class SessionNotifier extends Notifier<Session> {
  late SharedPreferences _prefs;

  @override
  Session build() => const Session(loading: true);

  Api get _api => ref.read(apiProvider);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final token = _prefs.getString('token');
    final userStr = _prefs.getString('user');
    _api.onUnauthorized = logout;
    if (token == null || userStr == null) {
      state = const Session();
      return;
    }
    _api.token = token;
    state = Session(token: token, user: jsonDecode(userStr) as Json);
    refresh();
  }

  Future<void> setAuth(String token, Json user) async {
    _api.token = token;
    await _prefs.setString('token', token);
    await _prefs.setString('user', jsonEncode(user));
    state = Session(token: token, user: user);
  }

  /// Re-fetch the current user (e.g. after activation).
  Future<void> refresh() async {
    if (state.token == null) return;
    try {
      final r = await _api.get('/me');
      final user = r['user'] as Json;
      await _prefs.setString('user', jsonEncode(user));
      state = Session(token: state.token, user: user);
    } catch (_) {}
  }

  Future<void> logout() async {
    _api.token = null;
    await _prefs.remove('token');
    await _prefs.remove('user');
    state = const Session();
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, Session>(SessionNotifier.new);
