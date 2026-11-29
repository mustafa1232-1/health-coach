import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'config.dart';

class RealtimeEvent {
  final String name;
  final dynamic data;
  RealtimeEvent(this.name, this.data);
}

class Realtime {
  io.Socket? _socket;
  final _ctrl = StreamController<RealtimeEvent>.broadcast();
  Stream<RealtimeEvent> get events => _ctrl.stream;
  Stream<RealtimeEvent> on(String name) => events.where((e) => e.name == name);

  void connect(String token) {
    disconnect();
    final s = io.io(
      AppConfig.apiUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).enableReconnection().enableAutoConnect().build(),
    );
    for (final ev in ['message', 'message_deleted', 'read', 'typing', 'presence', 'notification', 'signup', 'activity']) {
      s.on(ev, (d) => _ctrl.add(RealtimeEvent(ev, d)));
    }
    s.onConnect((_) => _ctrl.add(RealtimeEvent('connected', null)));
    _socket = s;
  }

  void emit(String ev, dynamic data) => _socket?.emit(ev, data);

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}

final realtimeProvider = Provider<Realtime>((ref) => Realtime());
