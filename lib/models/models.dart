class Profile {
  final String id;
  final String username;
  final String? displayName;
  final String? nickname;
  final DateTime? birthday;
  final String? bio;
  final String? avatarUrl;

  Profile({
    required this.id,
    required this.username,
    this.displayName,
    this.nickname,
    this.birthday,
    this.bio,
    this.avatarUrl,
  });

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      // Fall back instead of crashing if a row is missing a username —
      // this can happen with rows created before the auto-profile trigger
      // was fully set up.
      username: (map['username'] as String?) ?? 'user',
      displayName: map['display_name'] as String?,
      nickname: map['nickname'] as String?,
      birthday: map['birthday'] != null ? DateTime.tryParse(map['birthday'] as String) : null,
      bio: map['bio'] as String?,
      avatarUrl: map['avatar_url'] as String?,
    );
  }
}

class Post {
  final String id;
  final String userId;
  final String? caption;
  final String mediaUrl;
  final String mediaType; // 'image' or 'video'
  final String? thumbnailUrl;
  final String? musicUrl;
  final String? musicTitle;
  final int likeCount;
  final int commentCount;
  final int shareCount;
  final DateTime createdAt;
  final Profile? author;
  final bool likedByMe;
  final String? myReaction; // 'like', 'love', 'haha', 'wow', 'sad'
  final String? textOverlay;
  final String? textOverlayColor; // hex string, e.g. '#FFFFFF'
  final double? textOverlayX; // normalized 0..1 horizontal position
  final double? textOverlayY; // normalized 0..1 vertical position
  final bool savedByMe;

  Post({
    required this.id,
    required this.userId,
    this.caption,
    required this.mediaUrl,
    required this.mediaType,
    this.thumbnailUrl,
    this.musicUrl,
    this.musicTitle,
    required this.likeCount,
    required this.commentCount,
    required this.shareCount,
    required this.createdAt,
    this.author,
    this.likedByMe = false,
    this.myReaction,
    this.textOverlay,
    this.textOverlayColor,
    this.textOverlayX,
    this.textOverlayY,
    this.savedByMe = false,
  });

  factory Post.fromMap(Map<String, dynamic> map, {bool likedByMe = false, String? myReaction, bool savedByMe = false}) {
    return Post(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      caption: map['caption'] as String?,
      mediaUrl: (map['media_url'] as String?) ?? '',
      mediaType: (map['media_type'] as String?) ?? 'image',
      thumbnailUrl: map['thumbnail_url'] as String?,
      musicUrl: map['music_url'] as String?,
      musicTitle: map['music_title'] as String?,
      likeCount: (map['like_count'] ?? 0) as int,
      commentCount: (map['comment_count'] ?? 0) as int,
      shareCount: (map['share_count'] ?? 0) as int,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      author: map['profiles'] != null ? Profile.fromMap(map['profiles']) : null,
      likedByMe: likedByMe,
      myReaction: myReaction,
      textOverlay: map['text_overlay'] as String?,
      textOverlayColor: map['text_overlay_color'] as String?,
      textOverlayX: (map['text_overlay_x'] as num?)?.toDouble(),
      textOverlayY: (map['text_overlay_y'] as num?)?.toDouble(),
      savedByMe: savedByMe,
    );
  }
}

/// A 24-hour ephemeral "vibe" status shown as a ring around the user's avatar.
class UserStatus {
  final String userId;
  final String emoji;
  final String? text;
  final DateTime expiresAt;

  UserStatus({required this.userId, required this.emoji, this.text, required this.expiresAt});

  bool get isActive => DateTime.now().isBefore(expiresAt);

  factory UserStatus.fromMap(Map<String, dynamic> map) {
    return UserStatus(
      userId: map['user_id'] as String,
      emoji: (map['emoji'] as String?) ?? '💬',
      text: map['text'] as String?,
      expiresAt: DateTime.tryParse(map['expires_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

/// Available quick reactions, shown in the long-press picker on posts.
const Map<String, String> kReactionEmojis = {
  'like': '❤️',
  'love': '😍',
  'haha': '😂',
  'wow': '😮',
  'sad': '😢',
};

class Comment {
  final String id;
  final String postId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final DateTime? editedAt;
  final Profile? author;
  final String? parentCommentId;
  final int likeCount;
  final bool likedByMe;

  Comment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.editedAt,
    this.author,
    this.parentCommentId,
    this.likeCount = 0,
    this.likedByMe = false,
  });

  factory Comment.fromMap(Map<String, dynamic> map, {bool likedByMe = false}) {
    return Comment(
      id: map['id'] as String,
      postId: map['post_id'] as String,
      userId: map['user_id'] as String,
      content: (map['content'] as String?) ?? '',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      editedAt: map['edited_at'] != null ? DateTime.tryParse(map['edited_at'] as String) : null,
      author: map['profiles'] != null ? Profile.fromMap(map['profiles']) : null,
      parentCommentId: map['parent_comment_id'] as String?,
      likeCount: (map['like_count'] ?? 0) as int,
      likedByMe: likedByMe,
    );
  }
}

/// A 24-hour ephemeral photo/video, shown in the Stories tray at the top
/// of the feed (distinct from Vibe Status, which is text/emoji-only).
class Story {
  final String id;
  final String userId;
  final String mediaUrl;
  final String mediaType; // 'image' or 'video'
  final DateTime createdAt;
  final DateTime expiresAt;
  final int likeCount;
  final int viewCount;
  final int commentCount;
  final bool likedByMe;
  final String? caption;
  final String? captionColor; // hex string, e.g. '#FFFFFF'
  final double? captionX; // normalized 0..1 horizontal position
  final double? captionY; // normalized 0..1 vertical position
  final String? pollQuestion;
  final String? pollOptionA;
  final String? pollOptionB;
  final double? pollX; // normalized 0..1 horizontal position
  final double? pollY; // normalized 0..1 vertical position

  bool get hasPoll => pollQuestion != null && pollOptionA != null && pollOptionB != null;

  Story({
    required this.id,
    required this.userId,
    required this.mediaUrl,
    required this.mediaType,
    required this.createdAt,
    required this.expiresAt,
    this.likeCount = 0,
    this.viewCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
    this.caption,
    this.captionColor,
    this.captionX,
    this.captionY,
    this.pollQuestion,
    this.pollOptionA,
    this.pollOptionB,
    this.pollX,
    this.pollY,
  });

  factory Story.fromMap(Map<String, dynamic> map, {bool likedByMe = false}) {
    return Story(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      mediaUrl: (map['media_url'] as String?) ?? '',
      mediaType: (map['media_type'] as String?) ?? 'image',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      expiresAt: DateTime.tryParse(map['expires_at'] as String? ?? '') ?? DateTime.now(),
      likeCount: (map['like_count'] ?? 0) as int,
      viewCount: (map['view_count'] ?? 0) as int,
      commentCount: (map['comment_count'] ?? 0) as int,
      likedByMe: likedByMe,
      caption: map['caption'] as String?,
      captionColor: map['caption_color'] as String?,
      captionX: (map['caption_x'] as num?)?.toDouble(),
      captionY: (map['caption_y'] as num?)?.toDouble(),
      pollQuestion: map['poll_question'] as String?,
      pollOptionA: map['poll_option_a'] as String?,
      pollOptionB: map['poll_option_b'] as String?,
      pollX: (map['poll_x'] as num?)?.toDouble(),
      pollY: (map['poll_y'] as num?)?.toDouble(),
    );
  }

  Story copyWith({int? likeCount, int? viewCount, int? commentCount, bool? likedByMe}) {
    return Story(
      id: id,
      userId: userId,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      createdAt: createdAt,
      expiresAt: expiresAt,
      likeCount: likeCount ?? this.likeCount,
      viewCount: viewCount ?? this.viewCount,
      commentCount: commentCount ?? this.commentCount,
      likedByMe: likedByMe ?? this.likedByMe,
      caption: caption,
      captionColor: captionColor,
      captionX: captionX,
      captionY: captionY,
      pollQuestion: pollQuestion,
      pollOptionA: pollOptionA,
      pollOptionB: pollOptionB,
      pollX: pollX,
      pollY: pollY,
    );
  }
}

/// A comment left on a Story (separate table/thread from post comments).
class StoryComment {
  final String id;
  final String storyId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final Profile? author;

  StoryComment({
    required this.id,
    required this.storyId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.author,
  });

  factory StoryComment.fromMap(Map<String, dynamic> map) {
    return StoryComment(
      id: map['id'] as String,
      storyId: map['story_id'] as String,
      userId: map['user_id'] as String,
      content: (map['content'] as String?) ?? '',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      author: map['profiles'] != null ? Profile.fromMap(map['profiles']) : null,
    );
  }
}

class ChatMessage {
  final String id;
  final String senderId;
  final String recipientId;
  final String? content;
  final String? mediaUrl;
  final String messageType; // 'text', 'voice', 'image', 'video', 'file', 'post'
  final int? durationSeconds;
  final String? sharedPostId;
  final String? fileName;
  final int? fileSize;
  final String? replyToId;
  final DateTime? editedAt;
  final bool isRead;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.recipientId,
    this.content,
    this.mediaUrl,
    this.messageType = 'text',
    this.durationSeconds,
    this.sharedPostId,
    this.fileName,
    this.fileSize,
    this.replyToId,
    this.editedAt,
    required this.isRead,
    required this.createdAt,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as String,
      senderId: map['sender_id'] as String,
      recipientId: map['recipient_id'] as String,
      content: map['content'] as String?,
      mediaUrl: map['media_url'] as String?,
      messageType: (map['message_type'] ?? 'text') as String,
      durationSeconds: map['duration_seconds'] as int?,
      sharedPostId: map['shared_post_id'] as String?,
      fileName: map['file_name'] as String?,
      fileSize: map['file_size'] as int?,
      replyToId: map['reply_to_id'] as String?,
      editedAt: map['edited_at'] != null ? DateTime.tryParse(map['edited_at'] as String) : null,
      isRead: (map['is_read'] ?? false) as bool,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class GroupChat {
  final String id;
  final String name;
  final String? avatarUrl;
  final String createdBy;
  final DateTime createdAt;
  final List<Profile> members;
  final Set<String> adminIds;

  GroupChat({
    required this.id,
    required this.name,
    this.avatarUrl,
    required this.createdBy,
    required this.createdAt,
    this.members = const [],
    this.adminIds = const {},
  });

  factory GroupChat.fromMap(Map<String, dynamic> map, {List<Profile> members = const [], Set<String> adminIds = const {}}) {
    return GroupChat(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? 'Group',
      avatarUrl: map['avatar_url'] as String?,
      createdBy: map['created_by'] as String,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      members: members,
      adminIds: adminIds,
    );
  }
}

class GroupMessage {
  final String id;
  final String groupId;
  final String senderId;
  final String? content;
  final String? mediaUrl;
  final String messageType;
  final int? durationSeconds;
  final String? sharedPostId;
  final String? fileName;
  final int? fileSize;
  final String? replyToId;
  final DateTime? editedAt;
  final DateTime createdAt;
  final Profile? sender;

  GroupMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    this.content,
    this.mediaUrl,
    this.messageType = 'text',
    this.durationSeconds,
    this.sharedPostId,
    this.fileName,
    this.fileSize,
    this.replyToId,
    this.editedAt,
    required this.createdAt,
    this.sender,
  });

  factory GroupMessage.fromMap(Map<String, dynamic> map) {
    return GroupMessage(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      senderId: map['sender_id'] as String,
      content: map['content'] as String?,
      mediaUrl: map['media_url'] as String?,
      messageType: (map['message_type'] ?? 'text') as String,
      durationSeconds: map['duration_seconds'] as int?,
      sharedPostId: map['shared_post_id'] as String?,
      fileName: map['file_name'] as String?,
      fileSize: map['file_size'] as int?,
      replyToId: map['reply_to_id'] as String?,
      editedAt: map['edited_at'] != null ? DateTime.tryParse(map['edited_at'] as String) : null,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      sender: map['profiles'] != null ? Profile.fromMap(map['profiles']) : null,
    );
  }
}

class AppNotification {
  final String id;
  final String recipientId;
  final String actorId;
  final String type; // like, comment, follow, message
  final String? postId;
  final bool isRead;
  final DateTime createdAt;
  final Profile? actor;

  AppNotification({
    required this.id,
    required this.recipientId,
    required this.actorId,
    required this.type,
    this.postId,
    required this.isRead,
    required this.createdAt,
    this.actor,
  });

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    return AppNotification(
      id: map['id'] as String,
      recipientId: map['recipient_id'] as String,
      actorId: map['actor_id'] as String,
      type: (map['type'] as String?) ?? 'like',
      postId: map['post_id'] as String?,
      isRead: (map['is_read'] ?? false) as bool,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
      actor: map['profiles'] != null ? Profile.fromMap(map['profiles']) : null,
    );
  }
}

/// A single turn in the user's conversation with the built-in Vobe AI
/// assistant. `role` is either 'user' or 'assistant'.
class AiChatMessage {
  final String id;
  final String role;
  final String content;
  final DateTime createdAt;

  AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  bool get isUser => role == 'user';

  factory AiChatMessage.fromMap(Map<String, dynamic> map) {
    return AiChatMessage(
      id: map['id'] as String,
      role: map['role'] as String,
      content: map['content'] as String,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
