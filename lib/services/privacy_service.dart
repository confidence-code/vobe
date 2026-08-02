import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

/// The 4 WhatsApp-style visibility modes, shared by posts and stories.
enum VisibilityMode { everyone, followers, except, only }

extension VisibilityModeX on VisibilityMode {
  String get dbValue => switch (this) {
        VisibilityMode.everyone => 'everyone',
        VisibilityMode.followers => 'followers',
        VisibilityMode.except => 'except',
        VisibilityMode.only => 'only',
      };

  static VisibilityMode fromDb(String? value) => switch (value) {
        'followers' => VisibilityMode.followers,
        'except' => VisibilityMode.except,
        'only' => VisibilityMode.only,
        _ => VisibilityMode.everyone,
      };

  String get label => switch (this) {
        VisibilityMode.everyone => 'Everyone',
        VisibilityMode.followers => 'My followers',
        VisibilityMode.except => 'Everyone except...',
        VisibilityMode.only => 'Only share with...',
      };

  String get description => switch (this) {
        VisibilityMode.everyone => 'Anyone on Vobe can see this',
        VisibilityMode.followers => 'Only people who follow you',
        VisibilityMode.except => 'Your followers, except people you choose',
        VisibilityMode.only => 'Only the people you choose',
      };
}

/// Manages the current user's default privacy settings for posts and
/// stories, and the except/only people-lists behind them.
class PrivacyService {
  final SupabaseClient _client = Supabase.instance.client;
  String? get _myId => _client.auth.currentUser?.id;

  Future<VisibilityMode> getPostVisibility() async {
    final data =
        await _client.from('profiles').select('post_visibility').eq('id', _myId as Object).single();
    return VisibilityModeX.fromDb(data['post_visibility'] as String?);
  }

  Future<VisibilityMode> getStoryVisibility() async {
    final data =
        await _client.from('profiles').select('story_visibility').eq('id', _myId as Object).single();
    return VisibilityModeX.fromDb(data['story_visibility'] as String?);
  }

  Future<void> setPostVisibility(VisibilityMode mode) async {
    await _client.from('profiles').update({'post_visibility': mode.dbValue}).eq('id', _myId as Object);
  }

  Future<void> setStoryVisibility(VisibilityMode mode) async {
    await _client.from('profiles').update({'story_visibility': mode.dbValue}).eq('id', _myId as Object);
  }

  /// The current except/only list for [contentType] ('post' or 'story').
  Future<List<Profile>> getExceptions(String contentType) async {
    final rows = await _client
        .from('visibility_exceptions')
        .select('target_user_id, profiles!visibility_exceptions_target_user_id_fkey(*)')
        .eq('owner_id', _myId as Object)
        .eq('content_type', contentType);
    return (rows as List)
        .map((r) => Profile.fromMap(r['profiles'] as Map<String, dynamic>))
        .toList();
  }

  /// Replaces the entire except/only list for [contentType] with
  /// [profileIds] — simplest way to save changes from a multi-select picker.
  Future<void> setExceptions(String contentType, List<String> profileIds) async {
    await _client
        .from('visibility_exceptions')
        .delete()
        .eq('owner_id', _myId as Object)
        .eq('content_type', contentType);
    if (profileIds.isEmpty) return;
    await _client.from('visibility_exceptions').insert([
      for (final id in profileIds)
        {'owner_id': _myId, 'content_type': contentType, 'target_user_id': id},
    ]);
  }
}
