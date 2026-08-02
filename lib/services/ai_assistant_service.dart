import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

/// Talks to the built-in Vobe AI assistant. Message history is stored per
/// user in `ai_chat_messages`; actually generating a reply is delegated to
/// the `ai-chat` Supabase Edge Function so the Anthropic API key never has
/// to live in the client.
class AiAssistantService {
  final SupabaseClient _client = Supabase.instance.client;
  String? get _myId => _client.auth.currentUser?.id;

  Future<List<AiChatMessage>> fetchHistory() async {
    final myId = _myId;
    if (myId == null) return [];
    final data = await _client
        .from('ai_chat_messages')
        .select()
        .eq('user_id', myId)
        .order('created_at');
    return (data as List).map((e) => AiChatMessage.fromMap(e)).toList();
  }

  Future<void> clearHistory() async {
    final myId = _myId;
    if (myId == null) return;
    await _client.from('ai_chat_messages').delete().eq('user_id', myId);
  }

  /// Saves the user's message, asks the assistant for a reply, saves that
  /// too, and returns the reply text. Throws if the request fails — the
  /// caller should surface that so the user can retry. Pass the message
  /// history you already have loaded (before this new one) so the model
  /// gets full context without an extra round-trip fetch.
  Future<String> sendMessage(String content, List<AiChatMessage> priorHistory) async {
    final myId = _myId;
    if (myId == null) throw Exception('Not signed in');

    final userRow = await _client
        .from('ai_chat_messages')
        .insert({'user_id': myId, 'role': 'user', 'content': content})
        .select()
        .single();
    final userMessage = AiChatMessage.fromMap(userRow);

    final conversation = [...priorHistory, userMessage]
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    final result = await _client.functions.invoke(
      'ai-chat',
      body: {'messages': conversation},
    );

    final data = result.data as Map<String, dynamic>?;
    final reply = data?['reply'] as String?;
    if (reply == null || reply.isEmpty) {
      throw Exception(data?['error']?.toString() ?? 'The assistant didn\'t reply — try again.');
    }

    await _client
        .from('ai_chat_messages')
        .insert({'user_id': myId, 'role': 'assistant', 'content': reply});
    return reply;
  }
}
