import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/post_service.dart';
import '../services/presence_service.dart';
import '../services/status_service.dart';
import 'no_internet_placeholder.dart';
import '../theme/app_theme.dart';
import 'comment_sheet.dart';
import 'photo_viewer_screen.dart';
import 'share_post_sheet.dart';
import 'status_ring_avatar.dart';
import 'report_user_sheet.dart';

class PostCard extends StatefulWidget {
  final Post post;
  final VoidCallback? onChanged;
  final VoidCallback? onAuthorTap;

  const PostCard({super.key, required this.post, this.onChanged, this.onAuthorTap});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  final _service = PostService();
  final _statusService = StatusService();
  final _authService = AuthService();
  late bool _liked;
  late bool _saved;
  late int _likeCount;
  late int _shareCount;
  late String? _reaction;
  VideoPlayerController? _videoController;
  AudioPlayer? _audioPlayer;
  bool _musicPlaying = false;
  UserStatus? _authorStatus;
  bool? _isFollowing; // null while unknown/loading, or if this is my own post
  bool _followBusy = false;

  bool get _isOwnPost => widget.post.userId == _authService.currentUserId;

  @override
  void initState() {
    super.initState();
    _liked = widget.post.likedByMe;
    _saved = widget.post.savedByMe;
    _likeCount = widget.post.likeCount;
    _shareCount = widget.post.shareCount;
    _reaction = widget.post.myReaction;
    if (widget.post.mediaType == 'video') {
      _videoController = VideoPlayerController.networkUrl(Uri.parse(widget.post.mediaUrl))
        ..initialize().then((_) => setState(() {}));
    }
    if (widget.post.musicUrl != null) {
      _audioPlayer = AudioPlayer();
    }
    if (widget.post.userId.isNotEmpty) {
      _statusService.getStatus(widget.post.userId).then((s) {
        if (mounted) setState(() => _authorStatus = s);
      });
    }
    if (!_isOwnPost) {
      _service.isFollowing(widget.post.userId).then((following) {
        if (mounted) setState(() => _isFollowing = following);
      });
    }
  }

  Future<void> _toggleFollow() async {
    if (_isFollowing == null || _followBusy) return;
    setState(() {
      _followBusy = true;
      _isFollowing = !_isFollowing!;
    });
    try {
      if (_isFollowing!) {
        await _service.followUser(widget.post.userId);
      } else {
        await _service.unfollowUser(widget.post.userId);
      }
    } catch (e) {
      // revert on failure
      if (mounted) setState(() => _isFollowing = !_isFollowing!);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _toggleMusic() async {
    if (_audioPlayer == null) return;
    if (_musicPlaying) {
      await _audioPlayer!.pause();
    } else {
      if (_audioPlayer!.audioSource == null) {
        await _audioPlayer!.setUrl(widget.post.musicUrl!);
      }
      await _audioPlayer!.play();
    }
    setState(() => _musicPlaying = !_musicPlaying);
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  Widget _buildFollowButton() {
    final following = _isFollowing!;
    return GestureDetector(
      // Swallow the tap here so it doesn't also trigger onAuthorTap above.
      onTap: _followBusy ? null : _toggleFollow,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: following ? context.palette.card : AppColors.primaryPurple,
          border: Border.all(color: AppColors.primaryPurple),
          borderRadius: BorderRadius.circular(20),
        ),
        child: _followBusy
            ? const SizedBox(
                height: 14, width: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple),
              )
            : Text(
                following ? 'Following' : 'Follow',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: following ? AppColors.primaryPurple : Colors.white,
                ),
              ),
      ),
    );
  }

  /// Parses a stored '#RRGGBB' overlay color, falling back to white if
  /// missing or malformed.
  Color _parseOverlayColor(String? hex) {
    if (hex == null) return Colors.white;
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return Colors.white;
    return Color(0xFF000000 | value);
  }

  Future<void> _toggleLike() async {
    final wasLiked = _liked;
    setState(() {
      _liked = !_liked;
      _likeCount += _liked ? 1 : -1;
      _reaction = _liked ? 'like' : null;
    });
    await _service.toggleLike(widget.post.id, wasLiked);
  }

  Future<void> _toggleSave() async {
    final wasSaved = _saved;
    setState(() => _saved = !_saved);
    if (wasSaved) {
      await _service.unsavePost(widget.post.id);
    } else {
      await _service.savePost(widget.post.id);
    }
  }

  Future<void> _pickReaction() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: kReactionEmojis.entries.map((entry) {
            return GestureDetector(
              onTap: () => Navigator.of(context).pop(entry.key),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _reaction == entry.key ? context.palette.tint : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Text(entry.value, style: const TextStyle(fontSize: 30)),
              ),
            );
          }).toList(),
        ),
      ),
    );
    if (chosen == null) return;
    setState(() {
      if (!_liked) _likeCount += 1;
      _liked = true;
      _reaction = chosen;
    });
    await _service.setReaction(widget.post.id, chosen);
  }

  void _openComments() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CommentSheet(postId: widget.post.id),
    );
  }

  bool _sharing = false;

  void _openShareSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SharePostSheet(post: widget.post, onShareExternal: _shareExternal),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text("This can't be undone. Your post, likes, and comments on it will be removed."),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _service.deletePost(widget.post.id);
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete post: $e')),
        );
      }
    }
  }

  Future<void> _openReportSheet() async {
    final reported = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ReportUserSheet(reportedUserId: widget.post.userId, postId: widget.post.id),
    );
    if (reported == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report sent. Thanks for helping keep Vobe safe.')),
      );
    }
  }

  Future<void> _shareExternal() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final post = widget.post;
      // Download the actual image/video bytes so the share sheet can hand
      // WhatsApp/Facebook/etc. the real file, not just a link.
      final response = await http.get(Uri.parse(post.mediaUrl));
      if (response.statusCode != 200) {
        throw Exception('Could not download media (${response.statusCode})');
      }
      final isVideo = post.mediaType == 'video';
      final ext = isVideo ? 'mp4' : 'jpg';
      final mimeType = isVideo ? 'video/mp4' : 'image/jpeg';
      final xfile = XFile.fromData(
        response.bodyBytes,
        mimeType: mimeType,
        name: 'vobe_post.$ext',
      );

      final result = await Share.shareXFiles(
        [xfile],
        text: (post.caption?.isNotEmpty ?? false) ? post.caption : 'Shared from Vobe',
      );

      // Only bump the counter if the user actually picked an app and
      // completed the share — not if they just opened and dismissed the sheet.
      if (result.status == ShareResultStatus.success) {
        await _service.sharePost(post.id);
        if (mounted) setState(() => _shareCount += 1);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.palette.tint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: GestureDetector(
              onTap: widget.onAuthorTap,
              child: Row(
                children: [
                  ListenableBuilder(
                    listenable: PresenceService.instance,
                    builder: (context, _) => StatusRingAvatar(
                      avatarUrl: post.author?.avatarUrl,
                      displayName: post.author?.displayName ?? post.author?.username ?? 'Vobe user',
                      status: _authorStatus,
                      radius: 18,
                      isOnline: PresenceService.instance.isOnline(post.userId),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(post.author?.displayName ?? post.author?.username ?? 'Vobe user',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(timeago.format(post.createdAt),
                            style: TextStyle(fontSize: 12, color: context.palette.textMuted)),
                      ],
                    ),
                  ),
                  if (!_isOwnPost && _isFollowing != null) _buildFollowButton(),
                  if (!_isOwnPost)
                    IconButton(
                      icon: Icon(Icons.more_vert, color: context.palette.textMuted, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _openReportSheet,
                    ),
                  if (_isOwnPost)
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: context.palette.textMuted, size: 20),
                      padding: EdgeInsets.zero,
                      onSelected: (value) {
                        if (value == 'delete') _confirmDelete();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, color: Colors.red, size: 20),
                              SizedBox(width: 10),
                              Text('Delete post', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          ClipRRect(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      post.mediaType == 'image'
                          ? GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  PageRouteBuilder(
                                    opaque: false,
                                    barrierColor: Colors.black,
                                    pageBuilder: (_, __, ___) => PhotoViewerScreen(imageUrl: post.mediaUrl),
                                    transitionsBuilder: (_, animation, __, child) =>
                                        FadeTransition(opacity: animation, child: child),
                                  ),
                                );
                              },
                              child: CachedNetworkImage(
                                imageUrl: post.mediaUrl,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => Container(color: context.palette.tint),
                                errorWidget: (_, __, ___) => const NoInternetPlaceholder(),
                              ),
                            )
                          : (_videoController != null && _videoController!.value.isInitialized
                              ? GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _videoController!.value.isPlaying
                                          ? _videoController!.pause()
                                          : _videoController!.play();
                                    });
                                  },
                                  child: VideoPlayer(_videoController!),
                                )
                              : Container(color: context.palette.tint)),
                      if (post.textOverlay != null && post.textOverlay!.isNotEmpty)
                        Positioned(
                          left: (post.textOverlayX ?? 0.5) * constraints.maxWidth - 100,
                          top: (post.textOverlayY ?? 0.85) * constraints.maxHeight - 20,
                          width: 200,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.25),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                post.textOverlay!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _parseOverlayColor(post.textOverlayColor),
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (post.caption != null && post.caption!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Text(post.caption!),
            ),
          if (post.musicUrl != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: GestureDetector(
                onTap: _toggleMusic,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.palette.tint.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_musicPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: AppColors.primaryPurple, size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          post.musicTitle ?? 'Original audio',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: context.palette.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                GestureDetector(
                  onLongPress: _pickReaction,
                  child: IconButton(
                    icon: (_liked && _reaction != null && _reaction != 'like')
                        ? Text(kReactionEmojis[_reaction] ?? '❤️', style: const TextStyle(fontSize: 20))
                        : Icon(_liked ? Icons.favorite : Icons.favorite_border,
                            color: _liked ? Colors.redAccent : context.palette.textPrimary),
                    onPressed: _toggleLike,
                  ),
                ),
                Text('$_likeCount'),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.mode_comment_outlined),
                  onPressed: _openComments,
                ),
                Text('${post.commentCount}'),
                const SizedBox(width: 8),
                IconButton(
                  icon: _sharing
                      ? const SizedBox(
                          height: 18, width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple),
                        )
                      : const Icon(Icons.share_outlined),
                  onPressed: _sharing ? null : _openShareSheet,
                ),
                Text('$_shareCount'),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    _saved ? Icons.bookmark : Icons.bookmark_border,
                    color: _saved ? AppColors.primaryPurple : context.palette.textPrimary,
                  ),
                  tooltip: _saved ? 'Remove from saved' : 'Save post',
                  onPressed: _toggleSave,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
