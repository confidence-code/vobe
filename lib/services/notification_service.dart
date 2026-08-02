import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class NotificationService {
  final SupabaseClient _client = Supabase.instance.client;

  String? get _myId => _client.auth.currentUser?.id;

  Future<List<AppNotification>> fetchNotifications() async {
    final data = await _client
        .from('notifications')
        .select('*, profiles!notifications_actor_id_fkey(*)')
        .eq('recipient_id', _myId as Object)
        .order('created_at', ascending: false)
        .limit(50);
    return (data as List).map((e) {
      final map = Map<String, dynamic>.from(e);
      map['profiles'] = e['profiles'];
      return AppNotification.fromMap(map);
    }).toList();
  }

  Future<void> markAllRead() async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', _myId as Object);
  }

  RealtimeChannel subscribeToNotifications(void Function(Map<String, dynamic>) onInsert) {
    final channel = _client
        .channel('public:notifications')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          callback: (payload) => onInsert(payload.newRecord),
        )
        .subscribe();
    return channel;
  }
}
