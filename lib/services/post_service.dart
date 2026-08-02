import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class PostService {
  final SupabaseClient _client = Supabase.instance.client;
  final _uuid = const Uuid();

  String? get _myId => _client.auth.currentUser?.id;

  /// Upload a media file (image or video) as raw bytes to Supabase Storage
  /// and return its public URL. Bytes-based so it works on web too.
  Future<String> uploadMedia(Uint8List bytes, {required String ext, required bool isVideo}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('posts').uploadBinary(path, bytes);
    return _client.storage.from('posts').getPublicUrl(path);
  }

  /// Upload an audio file as raw bytes and return its public URL.
  Future<String> uploadMusic(Uint8List bytes, {String ext = 'mp3'}) async {
    final path = '$_myId/${_uuid.v4()}.$ext';
    await _client.storage.from('music').uploadBinary(path, bytes);
    return _client.storage.from('music').getPublicUrl(path);
  }

  Future<void> createPost({
    required String mediaUrl,
    required String mediaType,
    String? caption,
    String? thumbnailUrl,
    String? musicUrl,
    String? musicTitle,
    String? textOverlay,
    String? textOverlayColor,
    double? textOverlayX,
    double? textOverlayY,
  }) async {
    await _client.from('posts').insert({
      'user_id': _myId,
      'media_url': mediaUrl,
      'media_type': mediaType,
      'caption': caption,
      'thumbnail_url': thumbnailUrl,
      'music_url': musicUrl,
      'music_title': musicTitle,
      'text_overlay': textOverlay,
      'text_overlay_color': textOverlayColor,
      'text_overlay_x': textOverlayX,
      'text_overlay_y': textOverlayY,
    });
  }

  /// Shared helper: given raw post rows, attaches each post's like/reaction
  /// and saved state for the current user. Used by every fetch method so
  /// like/save state is consistent everywhere posts are listed.
  Future<List<Post>> _hydratePosts(List<Map<String, dynamic>> posts) async {
    if (posts.isEmpty) return [];
    final postIds = posts.map((p) => p['id'] as String).toList();

    final likedRows = await _client
        .from('likes')
        .select('post_id, reaction')
        .eq('user_id', _myId as Object)
        .inFilter('post_id', postIds);
    final reactionMap = {
      for (final row in (likedRows as List)) row['post_id'] as String: row['reaction'] as String,
    };

    final savedRows = await _client
        .from('saved_posts')
        .select('post_id')
        .eq('user_id', _myId as Object)
        .inFilter('post_id', postIds);
    final savedSet = (savedRows as List).map((row) => row['post_id'] as String).toSet();

    return posts
        .map((p) => Post.fromMap(
              p,
              likedByMe: reactionMap.containsKey(p['id']),
              myReaction: reactionMap[p['id']],
              savedByMe: savedSet.contains(p['id']),
            ))
        .toList();
  }

  /// Main feed: posts from people the user follows + their own, newest first.
  /// Falls back to a global feed if the user follows no one yet.
  Future<List<Post>> fetchFeed({int limit = 30, int offset = 0}) async {
    final data = await _client
        .from('posts')
        .select('*, profiles!posts_user_id_fkey(*)')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return _hydratePosts((data as List).cast<Map<String, dynamic>>());
  }

  /// Video-only feed for the Reels-style tab. Same underlying 'posts' table
  /// as the main feed — any video someone posts shows up in both places
  /// automatically, just like Instagram.
  Future<List<Post>> fetchVideoFeed({int limit = 30, int offset = 0}) async {
    final data = await _client
        .from('posts')
        .select('*, profiles!posts_user_id_fkey(*)')
        .eq('media_type', 'video')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return _hydratePosts((data as List).cast<Map<String, dynamic>>());
  }

  Future<List<Post>> fetchUserPosts(String userId) async {
    final data = await _client
        .from('posts')
        .select('*, profiles!posts_user_id_fkey(*)')
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return _hydratePosts((data as List).cast<Map<String, dynamic>>());
  }

  /// Posts whose caption mentions the given hashtag (with or without the
  /// leading '#'), newest first. Matches Instagram-style hashtag search —
  /// there's no separate hashtags table, so this searches caption text.
  Future<List<Post>> fetchPostsByHashtag(String tag, {int limit = 30, int offset = 0}) async {
    final cleanTag = tag.startsWith('#') ? tag.substring(1) : tag;
    final data = await _client
        .from('posts')
        .select('*, profiles!posts_user_id_fkey(*)')
        .ilike('caption', '%#$cleanTag%')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return _hydratePosts((data as List).cast<Map<String, dynamic>>());
  }

  /// Posts the current user has saved/bookmarked, most-recently-saved first.
  Future<List<Post>> fetchSavedPosts() async {
    final data = await _client
        .from('saved_posts')
        .select('created_at, posts!inner(*, profiles!posts_user_id_fkey(*))')
        .eq('user_id', _myId as Object)
        .order('created_at', ascending: false);
    final rows = (data as List).cast<Map<String, dynamic>>();
    final posts = rows.map((r) => Map<String, dynamic>.from(r['posts'] as Map)).toList();
    return _hydratePosts(posts);
  }

  Future<void> savePost(String postId) async {
    await _client.from('saved_posts').upsert(
      {'user_id': _myId, 'post_id': postId},
      onConflict: 'user_id,post_id',
    );
  }

  Future<void> unsavePost(String postId) async {
    await _client.from('saved_posts').delete().match({'post_id': postId, 'user_id': _myId as Object});
  }

  Future<void> toggleLike(String postId, bool currentlyLiked) async {
    if (currentlyLiked) {
      await _client.from('likes').delete().match({'post_id': postId, 'user_id': _myId as Object});
    } else {
      await _client.from('likes').insert({'post_id': postId, 'user_id': _myId});
    }
  }

  /// Set (or change) the reaction type on a post. Inserts if not yet reacted,
  /// otherwise updates the existing reaction — this is what makes Vobe's
  /// reactions richer than a single "like": long-press to pick love/haha/wow/sad.
  Future<void> setReaction(String postId, String reaction) async {
    final existing = await _client
        .from('likes')
        .select()
        .match({'post_id': postId, 'user_id': _myId as Object}).maybeSingle();
    if (existing == null) {
      await _client.from('likes').insert({'post_id': postId, 'user_id': _myId, 'reaction': reaction});
    } else {
      await _client
          .from('likes')
          .update({'reaction': reaction}).match({'post_id': postId, 'user_id': _myId as Object});
    }
  }

  Future<List<Comment>> fetchComments(String postId) async {
    final data = await _client
        .from('comments')
        .select('*, profiles!comments_user_id_fkey(*)')
        .eq('post_id', postId)
        .order('created_at', ascending: true);
    final rows = (data as List).cast<Map<String, dynamic>>();
    if (rows.isEmpty) return [];

    final commentIds = rows.map((c) => c['id'] as String).toList();
    final likedRows = await _client
        .from('comment_likes')
        .select('comment_id')
        .eq('user_id', _myId as Object)
        .inFilter('comment_id', commentIds);
    final likedSet = (likedRows as List).map((e) => e['comment_id'] as String).toSet();

    return rows.map((c) => Comment.fromMap(c, likedByMe: likedSet.contains(c['id']))).toList();
  }

  Future<void> addComment(String postId, String content, {String? parentCommentId}) async {
    await _client.from('comments').insert({
      'post_id': postId,
      'user_id': _myId,
      'content': content,
      'parent_comment_id': parentCommentId,
    });
  }

  Future<void> editComment(String commentId, String newContent) async {
    await _client
        .from('comments')
        .update({'content': newContent, 'edited_at': DateTime.now().toUtc().toIso8601String()})
        .match({'id': commentId, 'user_id': _myId as Object});
  }

  Future<void> deleteComment(String commentId) async {
    await _client.from('comments').delete().match({'id': commentId, 'user_id': _myId as Object});
  }

  Future<void> toggleCommentLike(String commentId, bool currentlyLiked) async {
    if (currentlyLiked) {
      await _client.from('comment_likes').delete().match({'comment_id': commentId, 'user_id': _myId as Object});
    } else {
      await _client.from('comment_likes').insert({'comment_id': commentId, 'user_id': _myId});
    }
  }

  Future<void> sharePost(String postId) async {
    await _client.from('shares').insert({'post_id': postId, 'user_id': _myId});
  }

  Future<void> deletePost(String postId) async {
    await _client.from('posts').delete().eq('id', postId);
  }

  // ---- Follows ----

  Future<void> followUser(String userId) async {
    await _client.from('follows').insert({'follower_id': _myId, 'following_id': userId});
  }

  Future<void> unfollowUser(String userId) async {
    await _client
        .from('follows')
        .delete()
        .match({'follower_id': _myId as Object, 'following_id': userId});
  }

  Future<bool> isFollowing(String userId) async {
    final data = await _client
        .from('follows')
        .select()
        .match({'follower_id': _myId as Object, 'following_id': userId}).maybeSingle();
    return data != null;
  }

  Future<int> followerCount(String userId) async {
    final data = await _client.from('follows').select().eq('following_id', userId);
    return (data as List).length;
  }

  Future<int> followingCount(String userId) async {
    final data = await _client.from('follows').select().eq('follower_id', userId);
    return (data as List).length;
  }

  Future<List<Profile>> fetchFollowers(String userId) async {
    final data = await _client
        .from('follows')
        .select('profiles!follows_follower_id_fkey(*)')
        .eq('following_id', userId);
    return (data as List).map((e) => Profile.fromMap(e['profiles'])).toList();
  }

  /// Profiles of everyone this user follows.
  Future<List<Profile>> fetchFollowing(String userId) async {
    final data = await _client
        .from('follows')
        .select('profiles!follows_following_id_fkey(*)')
        .eq('follower_id', userId);
    return (data as List).map((e) => Profile.fromMap(e['profiles'])).toList();
  }

  /// People eligible to "Send to" for in-app sharing: everyone who follows
  /// the current user plus everyone the current user follows, deduplicated.
  Future<List<Profile>> fetchShareTargets() async {
    final myId = _myId;
    if (myId == null) return [];
    final results = await Future.wait([fetchFollowers(myId), fetchFollowing(myId)]);
    final byId = <String, Profile>{};
    for (final list in results) {
      for (final p in list) {
        byId[p.id] = p;
      }
    }
    return byId.values.toList();
  }

  Future<Post?> fetchPostById(String postId) async {
    final data = await _client
        .from('posts')
        .select('*, profiles!posts_user_id_fkey(*)')
        .eq('id', postId)
        .maybeSingle();
    if (data == null) return null;
    final likedRow = await _client
        .from('likes')
        .select('reaction')
        .match({'post_id': postId, 'user_id': _myId as Object})
        .maybeSingle();
    final savedRow = await _client
        .from('saved_posts')
        .select()
        .match({'post_id': postId, 'user_id': _myId as Object})
        .maybeSingle();
    return Post.fromMap(
      data,
      likedByMe: likedRow != null,
      myReaction: likedRow?['reaction'] as String?,
      savedByMe: savedRow != null,
    );
  }
}
