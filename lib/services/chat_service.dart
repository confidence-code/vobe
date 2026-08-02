import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class ChatService {
  final SupabaseClient _client = Supabase.instance.client;
  final _uuid = const Uuid();

  String? get _myId => _client.auth.currentUser?.id;

  /// Returns the timestamp this user last cleared their view of a
  /// conversation with [partnerId], or null if never cleared.
  Future<DateTime?> _getClearedAt(String partnerId) async {
    final myId = _myId;
    if (myId == null) return null;
    final data = await _client
        .from('conversation_clears')
        .select('cleared_at')
        .match({'user_id': myId, 'partner_id': partnerId})
        .maybeSingle();
    if (data == null) return null;
    return DateTime.tryParse(data['cleared_at'] as String);
  }

  /// Returns the most recent message per conversation partner.
  Future<List<Map<String, dynamic>>> fetchConversations() async {
    final data = await _client
        .from('messages')
        .select()
        .or('sender_id.eq.$_myId,recipient_id.eq.$_myId')
        .order('created_at', ascending: false);

    final rows = (data as List).cast<Map<String, dynamic>>();

    // Load all of this user's "cleared at" timestamps in one query so we can
    // hide conversations that were cleared and have no newer messages since.
    final clears = await _client.from('conversation_clears').select().eq('user_id', _myId as Object);
    final clearedAtByPartner = <String, DateTime>{
      for (final c in (clears as List))
        c['partner_id'] as String: DateTime.tryParse(c['cleared_at'] as String) ?? DateTime(1970),
    };

    final Map<String, Map<String, dynamic>> latestByPartner = {};
    for (final row in rows) {
      final partnerId = row['sender_id'] == _myId ? row['recipient_id'] : row['sender_id'];
      final msgTime = DateTime.tryParse(row['created_at'] as String) ?? DateTime(1970);
      final clearedAt = clearedAtByPartner[partnerId];
      if (clearedAt != null && !msgTime.isAfter(clearedAt)) continue; // hidden, not newer than the clear
      latestByPartner.putIfAbsent(partnerId, () => row);
    }
    return latestByPartner.values.toList();
  }

  Future<List<ChatMessage>> fetchMessages(String partnerId) async {
    final data = await _client
        .from('messages')
        .select()
        .or('and(sender_id.eq.$_myId,recipient_id.eq.$partnerId),'
            'and(sender_id.eq.$partnerId,recipient_id.eq.$_myId)')
        .order('created_at', ascending: true);
    final messages = (data as List).map((e) => ChatMessage.fromMap(e)).toList();

    final clearedAt = await _getClearedAt(partnerId);
    if (clearedAt == null) return messages;
    return messages.where((m) => m.createdAt.isAfter(clearedAt)).toList();
  }

  /// "Delete chat" — clears this conversation from the current user's view.
  /// The other person's copy of the conversation is unaffected, since these
  /// are their sent messages and can't be deleted on their behalf.
  Future<void> clearConversation(String partnerId) async {
    final myId = _myId;
    if (myId == null) return;
    await _client.from('conversation_clears').upsert({
      'user_id': myId,
      'partner_id': partnerId,
      'cleared_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Clears every 1:1 conversation the current user has — same soft-clear
  /// mechanism as [clearConversation], just applied to every partner
  /// they've ever messaged at once.
  Future<void> clearAllConversations() async {
    final myId = _myId;
    if (myId == null) return;
    final data = await _client
        .from('messages')
        .select('sender_id, recipient_id')
        .or('sender_id.eq.$myId,recipient_id.eq.$myId');
    final rows = (data as List).cast<Map<String, dynamic>>();
    final partnerIds = <String>{
      for (final row in rows) row['sender_id'] == myId ? row['recipient_id'] as String : row['sender_id'] as String,
    };
    if (partnerIds.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _client.from('conversation_clears').upsert([
      for (final partnerId in partnerIds) {'user_id': myId, 'partner_id': partnerId, 'cleared_at': now},
    ]);
  }

  /// Upload a recorded voice note (as bytes) and return its public URL.
  Future<String> uploadVoiceNote(Uint8List bytes, {String ext = 'webm'}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('voice-notes').uploadBinary(path, bytes);
    return _client.storage.from('voice-notes').getPublicUrl(path);
  }

  /// Upload a photo, video, or generic file attached to a 1:1 message and
  /// return its public URL.
  Future<String> uploadChatMedia(Uint8List bytes, {required String ext}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('chat-media').uploadBinary(path, bytes);
    return _client.storage.from('chat-media').getPublicUrl(path);
  }

  Future<void> sendMessage({
    required String recipientId,
    String? content,
    String? mediaUrl,
    String messageType = 'text',
    int? durationSeconds,
    String? sharedPostId,
    String? fileName,
    int? fileSize,
    String? replyToId,
  }) async {
    await _client.from('messages').insert({
      'sender_id': _myId,
      'recipient_id': recipientId,
      'content': content,
      'media_url': mediaUrl,
      'message_type': messageType,
      'duration_seconds': durationSeconds,
      'shared_post_id': sharedPostId,
      'file_name': fileName,
      'file_size': fileSize,
      'reply_to_id': replyToId,
    });
  }

  /// Edits the text of a message the current user sent. Only touches
  /// `content` and `edited_at` — enforced server-side too, so this can't
  /// be used to change a message's type, media, or recipient.
  Future<void> editMessage(String messageId, String newContent) async {
    await _client.from('messages').update({
      'content': newContent,
      'edited_at': DateTime.now().toUtc().toIso8601String(),
    }).match({'id': messageId, 'sender_id': _myId as Object});
  }

  Future<void> markRead(String partnerId) async {
    await _client
        .from('messages')
        .update({'is_read': true})
        .match({'sender_id': partnerId, 'recipient_id': _myId as Object});
  }

  /// Subscribe to realtime updates for messages involving the current user.
  /// Returns the current daily-message streak with a partner (0 if none yet).
  Future<int> fetchStreak(String partnerId) async {
    final myId = _myId;
    if (myId == null) return 0;
    final a = myId.compareTo(partnerId) < 0 ? myId : partnerId;
    final b = myId.compareTo(partnerId) < 0 ? partnerId : myId;
    final data = await _client
        .from('streaks')
        .select('current_streak, last_interaction_date')
        .eq('user_a', a)
        .eq('user_b', b)
        .maybeSingle();
    if (data == null) return 0;
    // A streak "counts" as live if the pair interacted today or yesterday.
    final lastDate = DateTime.parse(data['last_interaction_date'] as String);
    final today = DateTime.now();
    final diff = DateTime(today.year, today.month, today.day)
        .difference(DateTime(lastDate.year, lastDate.month, lastDate.day))
        .inDays;
    if (diff > 1) return 0; // streak lapsed
    return (data['current_streak'] ?? 0) as int;
  }

  Future<void> deleteMessage(String messageId) async {
    await _client.from('messages').delete().eq('id', messageId);
  }

  RealtimeChannel subscribeToMessages(
    void Function(Map<String, dynamic>) onInsert, {
    void Function(Map<String, dynamic>)? onUpdate,
  }) {
    var builder = _client
        .channel('public:messages')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) => onInsert(payload.newRecord),
        );
    if (onUpdate != null) {
      builder = builder.onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'messages',
        callback: (payload) => onUpdate(payload.newRecord),
      );
    }
    return builder.subscribe();
  }

  // ---- Typing indicator ----
  //
  // A lightweight realtime broadcast channel shared by exactly two people
  // (named from their sorted ids so both sides land on the same channel).
  // Nothing is persisted to the database — it's just an ephemeral "is
  // typing right now" signal, same as WhatsApp's.

  String _typingChannelName(String partnerId) {
    final myId = _myId!;
    final sorted = [myId, partnerId]..sort();
    return 'typing:${sorted[0]}_${sorted[1]}';
  }

  /// Subscribes to the partner's typing broadcasts. Call [sendTypingStatus]
  /// on the same returned channel to send your own.
  RealtimeChannel subscribeToTyping(String partnerId, void Function(bool isTyping) onTypingChanged) {
    final channel = _client.channel(_typingChannelName(partnerId));
    channel.onBroadcast(
      event: 'typing',
      callback: (payload) {
        if (payload['user_id'] == partnerId) {
          onTypingChanged(payload['typing'] as bool? ?? false);
        }
      },
    );
    channel.subscribe();
    return channel;
  }

  Future<void> sendTypingStatus(RealtimeChannel channel, bool isTyping) async {
    await channel.sendBroadcastMessage(
      event: 'typing',
      payload: {'user_id': _myId, 'typing': isTyping},
    );
  }
}
