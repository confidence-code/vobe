import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/post_service.dart';
import '../screens/post/post_detail_screen.dart';
import '../theme/app_theme.dart';
import 'no_internet_placeholder.dart';

/// Chat bubble rendered for a message of type 'post' — a post shared
/// directly from the feed into a conversation. Tapping it fetches the
/// full post and opens it.
class SharedPostBubble extends StatefulWidget {
  final String? sharedPostId;
  final String? thumbnailUrl;
  final String? caption;
  final bool isMe;

  const SharedPostBubble({
    super.key,
    required this.sharedPostId,
    required this.thumbnailUrl,
    required this.caption,
    required this.isMe,
  });

  @override
  State<SharedPostBubble> createState() => _SharedPostBubbleState();
}

class _SharedPostBubbleState extends State<SharedPostBubble> {
  final _postService = PostService();
  bool _opening = false;

  Future<void> _open() async {
    final postId = widget.sharedPostId;
    if (postId == null || _opening) return;
    setState(() => _opening = true);
    try {
      final post = await _postService.fetchPostById(postId);
      if (!mounted) return;
      if (post == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This post is no longer available')),
        );
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostDetailScreen(post: post)));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: _open,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          width: 200,
          decoration: BoxDecoration(
            color: context.palette.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.palette.tint),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: widget.thumbnailUrl != null
                    ? Image.network(
                        widget.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const NoInternetPlaceholder(compact: true),
                      )
                    : Container(color: context.palette.tint, child: const Icon(Icons.image_outlined)),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    const Icon(Icons.play_circle_outline, size: 16, color: AppColors.primaryPurple),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        (widget.caption?.isNotEmpty ?? false) ? widget.caption! : 'View post',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.palette.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    if (_opening)
                      const SizedBox(
                        width: 14, height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
