import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class StoryService {
  final SupabaseClient _client = Supabase.instance.client;
  final _uuid = const Uuid();

  String? get _myId => _client.auth.currentUser?.id;

  Future<String> uploadStory(Uint8List bytes, {required String ext}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('stories').uploadBinary(path, bytes);
    return _client.storage.from('stories').getPublicUrl(path);
  }

  Future<void> createStory({
    required String mediaUrl,
    required String mediaType,
    String? caption,
    String? captionColor,
    double? captionX,
    double? captionY,
    String? pollQuestion,
    String? pollOptionA,
    String? pollOptionB,
    double? pollX,
    double? pollY,
  }) async {
    final expiresAt = DateTime.now().toUtc().add(const Duration(hours: 24));
    await _client.from('stories').insert({
      'user_id': _myId,
      'media_url': mediaUrl,
      'media_type': mediaType,
      'expires_at': expiresAt.toIso8601String(),
      'caption': caption,
      'caption_color': captionColor,
      'caption_x': captionX,
      'caption_y': captionY,
      'poll_question': pollQuestion,
      'poll_option_a': pollOptionA,
      'poll_option_b': pollOptionB,
      'poll_x': pollX,
      'poll_y': pollY,
    });
  }

  Future<void> deleteStory(String storyId) async {
    await _client.from('stories').delete().eq('id', storyId);
  }

  /// All active (non-expired) stories, grouped by author — with the current
  /// user's own stories always pinned first so "Your Story" reliably shows
  /// up as the first tray item.
  Future<List<MapEntry<Profile, List<Story>>>> fetchStoriesFeed() async {
    final data = await _client
        .from('stories')
        .select('*, profiles!stories_user_id_fkey(*)')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: true);

    final rows = (data as List).cast<Map<String, dynamic>>();
    if (rows.isEmpty) return [];

    final storyIds = rows.map((r) => r['id'] as String).toList();
    final likedRows = await _client
        .from('story_likes')
        .select('story_id')
        .eq('user_id', _myId as Object)
        .inFilter('story_id', storyIds);
    final likedSet = (likedRows as List).map((e) => e['story_id'] as String).toSet();

    final Map<String, Profile> profilesById = {};
    final Map<String, List<Story>> storiesById = {};
    final List<String> order = [];

    for (final row in rows) {
      if (row['profiles'] == null) continue;
      final profile = Profile.fromMap(row['profiles']);
      final story = Story.fromMap(row, likedByMe: likedSet.contains(row['id']));
      if (!storiesById.containsKey(profile.id)) {
        order.add(profile.id);
        storiesById[profile.id] = [];
        profilesById[profile.id] = profile;
      }
      storiesById[profile.id]!.add(story);
    }

    // Pin the current user's own group first, if present.
    order.sort((a, b) {
      if (a == _myId) return -1;
      if (b == _myId) return 1;
      return 0;
    });

    return order.map((id) => MapEntry(profilesById[id]!, storiesById[id]!)).toList();
  }

  // ---- Likes ----

  Future<void> toggleLike(String storyId, bool currentlyLiked) async {
    if (currentlyLiked) {
      await _client.from('story_likes').delete().match({'story_id': storyId, 'user_id': _myId as Object});
    } else {
      await _client.from('story_likes').insert({'story_id': storyId, 'user_id': _myId});
    }
  }

  /// Profiles of everyone who liked a story, newest first.
  Future<List<Profile>> fetchLikers(String storyId) async {
    final data = await _client
        .from('story_likes')
        .select('profiles!story_likes_user_id_fkey(*), created_at')
        .eq('story_id', storyId)
        .order('created_at', ascending: false);
    return (data as List).map((e) => Profile.fromMap(e['profiles'])).toList();
  }

  // ---- Views ----

  /// Records that the current user viewed this story. Safe to call
  /// repeatedly — a duplicate view is silently ignored (already viewed).
  Future<void> recordView(String storyId) async {
    final myId = _myId;
    if (myId == null) return;
    // Upsert instead of insert — re-viewing the same story is expected
    // (e.g. swiping back to it), so this should silently no-op rather
    // than firing a doomed insert that always 409s on the second view.
    await _client.from('story_views').upsert(
      {'story_id': storyId, 'user_id': myId},
      onConflict: 'story_id,user_id',
    );
  }

  /// Profiles of everyone who viewed a story, newest first. Only the story
  /// author is allowed to see this list (enforced by RLS).
  Future<List<Profile>> fetchViewers(String storyId) async {
    final data = await _client
        .from('story_views')
        .select('profiles!story_views_user_id_fkey(*), created_at')
        .eq('story_id', storyId)
        .order('created_at', ascending: false);
    return (data as List).map((e) => Profile.fromMap(e['profiles'])).toList();
  }

  // ---- Comments ----

  Future<List<StoryComment>> fetchComments(String storyId) async {
    final data = await _client
        .from('story_comments')
        .select('*, profiles!story_comments_user_id_fkey(*)')
        .eq('story_id', storyId)
        .order('created_at', ascending: true);
    return (data as List).map((e) => StoryComment.fromMap(e)).toList();
  }

  Future<void> addComment(String storyId, String content) async {
    await _client.from('story_comments').insert({
      'story_id': storyId,
      'user_id': _myId,
      'content': content,
    });
  }

  // ---- Polls ----

  /// Casts (or changes) the current user's vote on a story's poll.
  /// Upserts so tapping the other option afterward switches the vote
  /// instead of erroring on the unique(story_id, voter_id) constraint.
  Future<void> voteOnPoll(String storyId, String option) async {
    await _client.from('story_poll_votes').upsert(
      {'story_id': storyId, 'voter_id': _myId, 'option': option},
      onConflict: 'story_id,voter_id',
    );
  }

  /// The current user's vote on this poll ('a', 'b'), or null if they
  /// haven't voted yet.
  Future<String?> getMyVote(String storyId) async {
    final myId = _myId;
    if (myId == null) return null;
    final data = await _client
        .from('story_poll_votes')
        .select('option')
        .eq('story_id', storyId)
        .eq('voter_id', myId)
        .maybeSingle();
    return data?['option'] as String?;
  }

  /// Vote counts for each option: {'a': count, 'b': count}.
  Future<Map<String, int>> getPollResults(String storyId) async {
    final data = await _client.from('story_poll_votes').select('option').eq('story_id', storyId);
    final rows = (data as List).cast<Map<String, dynamic>>();
    var a = 0, b = 0;
    for (final row in rows) {
      if (row['option'] == 'a') a++;
      if (row['option'] == 'b') b++;
    }
    return {'a': a, 'b': b};
  }
}
