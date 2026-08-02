import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class GroupService {
  final SupabaseClient _client = Supabase.instance.client;
  final _uuid = const Uuid();

  String? get _myId => _client.auth.currentUser?.id;

  /// Upload a recorded voice note (as bytes) and return its public URL.
  /// Reuses the same 'voice-notes' bucket as 1:1 chat.
  Future<String> uploadVoiceNote(Uint8List bytes, {String ext = 'wav'}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('voice-notes').uploadBinary(path, bytes);
    return _client.storage.from('voice-notes').getPublicUrl(path);
  }

  /// Creates a group with the given name and member ids (the current user
  /// is added automatically as a member/owner, and starts as the group's
  /// first admin — same as WhatsApp).
  Future<GroupChat> createGroup({required String name, required List<String> memberIds}) async {
    final myId = _myId;
    if (myId == null) throw Exception('Not signed in');

    final groupRow = await _client
        .from('groups')
        .insert({'name': name, 'created_by': myId})
        .select()
        .single();

    final otherIds = {...memberIds}..remove(myId);
    await _client.from('group_members').insert([
      {'group_id': groupRow['id'], 'user_id': myId, 'is_admin': true},
      for (final id in otherIds) {'group_id': groupRow['id'], 'user_id': id, 'is_admin': false},
    ]);

    final result = await _fetchMembersAndAdmins(groupRow['id'] as String);
    return GroupChat.fromMap(groupRow, members: result.$1, adminIds: result.$2);
  }

  /// Returns (members, adminIds) together in one call, since the members
  /// screen needs both every time it loads.
  Future<(List<Profile>, Set<String>)> _fetchMembersAndAdmins(String groupId) async {
    final data = await _client
        .from('group_members')
        .select('is_admin, profiles!group_members_user_id_fkey(*)')
        .eq('group_id', groupId);
    final rows = (data as List).cast<Map<String, dynamic>>();
    final members = rows.map((r) => Profile.fromMap(r['profiles'])).toList();
    final adminIds = {
      for (final r in rows)
        if (r['is_admin'] == true) (r['profiles']['id'] as String),
    };
    return (members, adminIds);
  }

  Future<List<Profile>> _fetchMembers(String groupId) async {
    final result = await _fetchMembersAndAdmins(groupId);
    return result.$1;
  }

  /// All groups the current user belongs to, most recently active first.
  Future<List<GroupChat>> fetchMyGroups() async {
    final myId = _myId;
    if (myId == null) return [];
    final membership = await _client.from('group_members').select('group_id').eq('user_id', myId);
    final groupIds = (membership as List).map((e) => e['group_id'] as String).toList();
    if (groupIds.isEmpty) return [];

    final data = await _client.from('groups').select().inFilter('id', groupIds).order('created_at', ascending: false);
    final groups = <GroupChat>[];
    for (final row in (data as List)) {
      final result = await _fetchMembersAndAdmins(row['id'] as String);
      groups.add(GroupChat.fromMap(row, members: result.$1, adminIds: result.$2));
    }
    return groups;
  }

  /// Refetches a single group's current members + admin list — used by the
  /// group members screen so it always shows live state.
  Future<GroupChat> fetchGroup(String groupId) async {
    final row = await _client.from('groups').select().eq('id', groupId).single();
    final result = await _fetchMembersAndAdmins(groupId);
    return GroupChat.fromMap(row, members: result.$1, adminIds: result.$2);
  }

  /// Preview info (last message + time) for the current user's groups.
  Future<Map<String, GroupMessage?>> fetchLastMessages(List<String> groupIds) async {
    if (groupIds.isEmpty) return {};
    final data = await _client
        .from('group_messages')
        .select('*, profiles!group_messages_sender_id_fkey(*)')
        .inFilter('group_id', groupIds)
        .order('created_at', ascending: false);
    final Map<String, GroupMessage?> result = {};
    for (final row in (data as List)) {
      final msg = GroupMessage.fromMap(row);
      result.putIfAbsent(msg.groupId, () => msg);
    }
    return result;
  }

  Future<List<GroupMessage>> fetchMessages(String groupId) async {
    final data = await _client
        .from('group_messages')
        .select('*, profiles!group_messages_sender_id_fkey(*)')
        .eq('group_id', groupId)
        .order('created_at', ascending: true);
    return (data as List).map((e) => GroupMessage.fromMap(e)).toList();
  }

  /// Upload a photo, video, or generic file attached to a group message and
  /// return its public URL. Reuses the same 'chat-media' bucket as 1:1 chat.
  Future<String> uploadChatMedia(Uint8List bytes, {required String ext}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('chat-media').uploadBinary(path, bytes);
    return _client.storage.from('chat-media').getPublicUrl(path);
  }

  Future<void> sendMessage({
    required String groupId,
    String? content,
    String? mediaUrl,
    String messageType = 'text',
    int? durationSeconds,
    String? sharedPostId,
    String? fileName,
    int? fileSize,
    String? replyToId,
  }) async {
    await _client.from('group_messages').insert({
      'group_id': groupId,
      'sender_id': _myId,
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

  /// Sender-only (matches 1:1 chat's editMessage): edits a text message's
  /// content and stamps edited_at.
  Future<void> editMessage(String messageId, String newContent) async {
    await _client.from('group_messages').update({
      'content': newContent,
      'edited_at': DateTime.now().toUtc().toIso8601String(),
    }).match({'id': messageId, 'sender_id': _myId as Object});
  }

  Future<void> deleteMessage(String messageId) async {
    await _client.from('group_messages').delete().eq('id', messageId);
  }

  /// Admin-only (enforced by RLS): adds someone to the group.
  Future<void> addMember(String groupId, String userId) async {
    await _client.from('group_members').insert({'group_id': groupId, 'user_id': userId, 'is_admin': false});
  }

  /// Admin-only (enforced by RLS): removes someone from the group.
  Future<void> removeMember(String groupId, String userId) async {
    await _client.from('group_members').delete().match({'group_id': groupId, 'user_id': userId});
  }

  /// Admin-only (enforced by RLS): promotes or demotes another member's
  /// admin status — same as WhatsApp's "Make group admin" / "Dismiss as
  /// admin" options.
  Future<void> setAdmin(String groupId, String userId, bool isAdmin) async {
    await _client
        .from('group_members')
        .update({'is_admin': isAdmin})
        .match({'group_id': groupId, 'user_id': userId});
  }

  Future<void> leaveGroup(String groupId) async {
    final myId = _myId;
    if (myId == null) return;
    await _client.from('group_members').delete().match({'group_id': groupId, 'user_id': myId});
  }

  RealtimeChannel subscribeToGroupMessages(
    String groupId,
    void Function(Map<String, dynamic>) onInsert, {
    void Function(Map<String, dynamic>)? onUpdate,
  }) {
    var builder = _client
        .channel('public:group_messages:$groupId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'group_messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'group_id', value: groupId),
          callback: (payload) => onInsert(payload.newRecord),
        );
    if (onUpdate != null) {
      builder = builder.onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'group_messages',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'group_id', value: groupId),
        callback: (payload) => onUpdate(payload.newRecord),
      );
    }
    return builder.subscribe();
  }
}
