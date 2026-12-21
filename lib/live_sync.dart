import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgresChangeEvent, RealtimeChannel;

import 'common.dart' show db;

/// Live sync between devices.
///
/// One realtime channel listens for changes to the shared tables. Screens that
/// use [LiveRefresh] reload themselves (quietly, keeping what is on screen)
/// when one of their tables changes on any device: phone, PC or another admin.
/// Supabase only sends a change to users allowed to read that row (RLS).
class LiveSync {
  LiveSync._();

  static const tables = [
    'customers',
    'plans',
    'bills',
    'payments',
    'tickets',
    'payment_reports',
    'announcements',
    'expenses',
    'profiles',
    'company_settings',
  ];

  /// Emits a table name, or '*' when everything should reload (app resumed, reconnected).
  static final _changes = StreamController<String>.broadcast();
  static Stream<String> get changes => _changes.stream;

  static RealtimeChannel? _channel;
  static AppLifecycleListener? _life;
  static bool _wasDisconnected = false;

  static void start() {
    if (_channel != null) return;
    var ch = db.channel('live-sync');
    for (final t in tables) {
      ch = ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: t, callback: (_) => _changes.add(t));
    }
    _channel = ch.subscribe((status, [error]) {
      final ok = status.name == 'subscribed';
      // After a dropped connection, changes may have been missed: reload everything once.
      if (ok && _wasDisconnected) _changes.add('*');
      _wasDisconnected = !ok;
    });
    // Phones pause the connection in the background; catch up when the app comes back.
    _life ??= AppLifecycleListener(onResume: () => _changes.add('*'));
  }

  static Future<void> stop() async {
    final ch = _channel;
    _channel = null;
    _wasDisconnected = false;
    if (ch != null) await db.removeChannel(ch);
  }
}

/// Add to a screen's State to reload it when its tables change on another device.
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  /// Tables this screen shows.
  Set<String> get liveTables;

  /// Reload the screen's data (without a loading flash: [Loader] keeps old data while it loads).
  void onLiveChange();

  StreamSubscription<String>? _liveSub;
  Timer? _liveDebounce;

  @override
  void initState() {
    super.initState();
    _liveSub = LiveSync.changes.where((t) => t == '*' || liveTables.contains(t)).listen((_) {
      // Bulk changes (e.g. generating bills) arrive as many events: reload once.
      _liveDebounce?.cancel();
      _liveDebounce = Timer(const Duration(milliseconds: 600), () {
        if (mounted) onLiveChange();
      });
    });
  }

  @override
  void dispose() {
    _liveDebounce?.cancel();
    _liveSub?.cancel();
    super.dispose();
  }
}
