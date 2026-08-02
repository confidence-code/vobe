import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tracks which users are currently online using Supabase Realtime Presence.
///
/// Call [start] once after the user signs in (e.g. from HomeScreen's
/// initState) and [stop] when they sign out, so we don't leave a stale
/// channel connected. Widgets that want to react to presence changes should
/// wrap themselves in a `ListenableBuilder`/`AnimatedBuilder` listening to
/// `PresenceService.instance`.
class PresenceService extends ChangeNotifier {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  final SupabaseClient _client = Supabase.instance.client;
  RealtimeChannel? _channel;
  String? _myId;
  Set<String> _onlineIds = {};

  Set<String> get onlineUserIds => _onlineIds;
  bool isOnline(String userId) => _onlineIds.contains(userId);

  void start(String myUserId) {
    if (_channel != null) return; // already tracking
    _myId = myUserId;
    final channel = _client.channel('online-users');
    channel
        .onPresenceSync((_) => _syncFromState(channel))
        .onPresenceJoin((_) => _syncFromState(channel))
        .onPresenceLeave((_) => _syncFromState(channel))
        .subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track({
          'user_id': myUserId,
          'online_at': DateTime.now().toIso8601String(),
        });
      }
    });
    _channel = channel;
  }

  void _syncFromState(RealtimeChannel channel) {
    final states = channel.presenceState();
    final ids = <String>{};
    for (final state in states) {
      for (final presence in state.presences) {
        final uid = presence.payload['user_id'];
        if (uid is String) ids.add(uid);
      }
    }
    // Always include ourselves — presence events can lag by a beat right
    // after subscribing, which would otherwise flash our own dot off.
    if (_myId != null) ids.add(_myId!);
    _onlineIds = ids;
    notifyListeners();
  }

  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    _myId = null;
    if (channel != null) {
      await channel.untrack();
      await _client.removeChannel(channel);
    }
    _onlineIds = {};
    notifyListeners();
  }
}
