import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class StatusService {
  final SupabaseClient _client = Supabase.instance.client;

  String? get _myId => _client.auth.currentUser?.id;

  /// Set (or replace) your current vibe status. Expires in 24 hours.
  Future<void> setStatus({required String emoji, String? text}) async {
    final expiresAt = DateTime.now().toUtc().add(const Duration(hours: 24));
    await _client.from('statuses').upsert({
      'user_id': _myId,
      'emoji': emoji,
      'text': text,
      'expires_at': expiresAt.toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> clearStatus() async {
    if (_myId == null) return;
    await _client.from('statuses').delete().eq('user_id', _myId as Object);
  }

  /// Returns the active status for a user, or null if none / expired.
  Future<UserStatus?> getStatus(String userId) async {
    final data = await _client.from('statuses').select().eq('user_id', userId).maybeSingle();
    if (data == null) return null;
    final status = UserStatus.fromMap(data);
    return status.isActive ? status : null;
  }

  /// Bulk-fetch active statuses for a list of users (e.g. everyone in the feed)
  /// to avoid N+1 queries when rendering status rings.
  Future<Map<String, UserStatus>> getStatusesFor(List<String> userIds) async {
    if (userIds.isEmpty) return {};
    final data = await _client
        .from('statuses')
        .select()
        .inFilter('user_id', userIds)
        .gt('expires_at', DateTime.now().toUtc().toIso8601String());
    final map = <String, UserStatus>{};
    for (final row in (data as List)) {
      final status = UserStatus.fromMap(row);
      map[status.userId] = status;
    }
    return map;
  }

  /// All currently-active vibe statuses across Vobe, newest first, with the
  /// profile attached — powers the "Vibes" tray at the top of the feed.
  Future<List<MapEntry<Profile, UserStatus>>> getActiveStatusesFeed({int limit = 20}) async {
    final data = await _client
        .from('statuses')
        .select('*, profiles!statuses_user_id_fkey(*)')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('updated_at', ascending: false)
        .limit(limit);
    final results = <MapEntry<Profile, UserStatus>>[];
    for (final row in (data as List)) {
      if (row['profiles'] == null) continue;
      final profile = Profile.fromMap(row['profiles']);
      final status = UserStatus.fromMap(row);
      results.add(MapEntry(profile, status));
    }
    return results;
  }
}
