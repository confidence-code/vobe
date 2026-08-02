import 'package:supabase_flutter/supabase_flutter.dart';

/// Tracks which 1:1 chats and groups the current user has muted.
class MuteService {
  final SupabaseClient _client = Supabase.instance.client;
  String? get _myId => _client.auth.currentUser?.id;

  /// All muted conversation ids of [type] ('dm' or 'group') for the
  /// current user, as a Set for cheap `.contains()` lookups in list UIs.
  Future<Set<String>> fetchMutedIds(String type) async {
    final myId = _myId;
    if (myId == null) return {};
    final data = await _client
        .from('muted_conversations')
        .select('conversation_id')
        .eq('user_id', myId)
        .eq('conversation_type', type);
    return (data as List).map((row) => row['conversation_id'] as String).toSet();
  }

  Future<void> mute(String type, String conversationId) async {
    await _client.from('muted_conversations').upsert(
      {'user_id': _myId, 'conversation_type': type, 'conversation_id': conversationId},
      onConflict: 'user_id,conversation_type,conversation_id',
    );
  }

  Future<void> unmute(String type, String conversationId) async {
    await _client
        .from('muted_conversations')
        .delete()
        .eq('user_id', _myId as Object)
        .eq('conversation_type', type)
        .eq('conversation_id', conversationId);
  }
}
