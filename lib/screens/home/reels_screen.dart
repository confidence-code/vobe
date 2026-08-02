import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/comment_sheet.dart';
import '../../widgets/share_post_sheet.dart';
import '../profile_screen_router.dart';

/// Full-screen vertical video feed ("video bar"), just like Instagram Reels.
/// Pulls from the same `posts` table as the main Feed — filtered to
/// media_type == 'video' — so any video a user posts automatically shows
/// up here AND in the regular Feed at the same time.
class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key});

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final _service = PostService();
  final _authService = AuthService();
  final _pageController = PageController();
  List<Post> _videos = [];
  bool _loading = true;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final videos = await _service.fetchVideoFeed();
    if (mounted) setState(() {
      _videos = videos;
      _loading = false;
    });
  }

  void _onPageChanged(int index) {
    setState(() => _activeIndex = index);
  }

  Future<void> _toggleLike(int index) async {
    final post = _videos[index];
    final wasLiked = post.likedByMe;
    setState(() {
      _videos[index] = Post(
        id: post.id,
        userId: post.userId,
        caption: post.caption,
        mediaUrl: post.mediaUrl,
        mediaType: post.mediaType,
        thumbnailUrl: post.thumbnailUrl,
        musicUrl: post.musicUrl,
        musicTitle: post.musicTitle,
        likeCount: post.likeCount + (wasLiked ? -1 : 1),
        commentCount: post.commentCount,
        shareCount: post.shareCount,
        createdAt: post.createdAt,
        author: post.author,
        likedByMe: !wasLiked,
        myReaction: wasLiked ? null : 'like',
      );
    });
    await _service.toggleLike(post.id, wasLiked);
  }

  Future<void> _deleteVideo(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete video?'),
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
      await _service.deletePost(_videos[index].id);
      if (mounted) setState(() => _videos.removeAt(index));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete video: $e')),
        );
      }
    }
  }

  void _openComments(String postId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => CommentSheet(postId: postId),
    );
  }

  void _openAuthorProfile(String userId) {
    openProfile(context, userId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _videos.isEmpty
              ? const Center(
                  child: Text('No videos yet', style: TextStyle(color: Colors.white70)),
                )
              : PageView.builder(
                  controller: _pageController,
                  scrollDirection: Axis.vertical,
                  itemCount: _videos.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) {
                    return _ReelItem(
                      post: _videos[index],
                      isActive: index == _activeIndex,
                      isMine: _videos[index].userId == _authService.currentUserId,
                      onLike: () => _toggleLike(index),
                      onComment: () => _openComments(_videos[index].id),
                      onAuthorTap: () => _openAuthorProfile(_videos[index].userId),
                      onDelete: () => _deleteVideo(index),
                    );
                  },
                ),
    );
  }
}

class _ReelItem extends StatefulWidget {
  final Post post;
  final bool isActive;
  final bool isMine;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onAuthorTap;
  final VoidCallback onDelete;

  const _ReelItem({
    required this.post,
    required this.isActive,
    required this.isMine,
    required this.onLike,
    required this.onComment,
    required this.onAuthorTap,
    required this.onDelete,
  });

  @override
  State<_ReelItem> createState() => _ReelItemState();
}

class _ReelItemState extends State<_ReelItem> {
  VideoPlayerController? _controller;
  bool _muted = false;
  final _postService = PostService();
  late int _shareCount;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _shareCount = widget.post.shareCount;
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.post.mediaUrl))
      ..setLooping(true)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {});
        if (widget.isActive) _controller?.play();
      });
  }

  @override
  void didUpdateWidget(covariant _ReelItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _controller?.play();
    } else if (!widget.isActive && oldWidget.isActive) {
      _controller?.pause();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    setState(() {
      _muted = !_muted;
      _controller?.setVolume(_muted ? 0 : 1);
    });
  }

  void _openShareSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SharePostSheet(post: widget.post, onShareExternal: _shareExternal),
    );
  }

  Future<void> _shareExternal() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final post = widget.post;
      final response = await http.get(Uri.parse(post.mediaUrl));
      if (response.statusCode != 200) {
        throw Exception('Could not download media (${response.statusCode})');
      }
      final xfile = XFile.fromData(
        response.bodyBytes,
        mimeType: 'video/mp4',
        name: 'vobe_reel.mp4',
      );

      final result = await Share.shareXFiles(
        [xfile],
        text: (post.caption?.isNotEmpty ?? false) ? post.caption : 'Shared from Vobe',
      );

      if (result.status == ShareResultStatus.success) {
        await _postService.sharePost(post.id);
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
    final controller = _controller;
    return GestureDetector(
      onTap: () {
        if (controller == null || !controller.value.isInitialized) return;
        setState(() {
          controller.value.isPlaying ? controller.pause() : controller.play();
        });
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          controller != null && controller.value.isInitialized
              ? FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.size.width,
                    height: controller.value.size.height,
                    child: VideoPlayer(controller),
                  ),
                )
              : const Center(child: CircularProgressIndicator(color: Colors.white)),
          // Bottom gradient + caption/author
          Positioned(
            left: 0,
            right: 70,
            bottom: 24,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: widget.onAuthorTap,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: AppColors.lightPurple,
                            backgroundImage:
                                post.author?.avatarUrl != null ? NetworkImage(post.author!.avatarUrl!) : null,
                            child: post.author?.avatarUrl == null
                                ? const Icon(Icons.person, color: AppColors.primaryPurple, size: 18)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            post.author?.username ?? 'user',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    if (post.caption != null && post.caption!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        post.caption!,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Right-side action rail
          Positioned(
            right: 12,
            bottom: 24,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: widget.onLike,
                    child: Icon(
                      post.likedByMe ? Icons.favorite : Icons.favorite_border,
                      color: post.likedByMe ? Colors.redAccent : Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${post.likeCount}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: widget.onComment,
                    child: const Icon(Icons.mode_comment_outlined, color: Colors.white, size: 28),
                  ),
                  const SizedBox(height: 4),
                  Text('${post.commentCount}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: _sharing ? null : _openShareSheet,
                    child: _sharing
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.share_outlined, color: Colors.white, size: 26),
                  ),
                  const SizedBox(height: 4),
                  Text('$_shareCount', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: _toggleMute,
                    child: Icon(_muted ? Icons.volume_off : Icons.volume_up, color: Colors.white, size: 26),
                  ),
                  if (widget.isMine) ...[
                    const SizedBox(height: 20),
                    GestureDetector(
                      onTap: widget.onDelete,
                      child: const Icon(Icons.delete_outline, color: Colors.white, size: 26),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
