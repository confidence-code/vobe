import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../models/models.dart';
import '../services/story_service.dart';
import '../theme/app_theme.dart';
import '../screens/profile_screen_router.dart';

/// Read-only(ish) list of comments left on a story, shown to the story's
/// author. Reuses the visual language of the post CommentSheet.
class StoryCommentSheet extends StatefulWidget {
  final String storyId;
  const StoryCommentSheet({super.key, required this.storyId});

  @override
  State<StoryCommentSheet> createState() => _StoryCommentSheetState();
}

class _StoryCommentSheetState extends State<StoryCommentSheet> {
  final _service = StoryService();
  List<StoryComment> _comments = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final comments = await _service.fetchComments(widget.storyId);
    if (mounted) setState(() {
      _comments = comments;
      _loading = false;
    });
  }

  void _openAuthorProfile(StoryComment c) {
    Navigator.of(context).pop();
    openProfile(context, c.userId);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(
            color: context.palette.tint, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 12),
          const Text('Story Replies', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const Divider(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                : _comments.isEmpty
                    ? Center(child: Text('No replies yet', style: TextStyle(color: context.palette.textMuted)))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _comments.length,
                        itemBuilder: (context, i) {
                          final c = _comments[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GestureDetector(
                                  onTap: () => _openAuthorProfile(c),
                                  child: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: context.palette.tint,
                                    backgroundImage: c.author?.avatarUrl != null ? NetworkImage(c.author!.avatarUrl!) : null,
                                    child: c.author?.avatarUrl == null
                                        ? const Icon(Icons.person, size: 16, color: AppColors.primaryPurple)
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GestureDetector(
                                        onTap: () => _openAuthorProfile(c),
                                        child: Text(c.author?.username ?? 'user',
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                      ),
                                      Text(c.content),
                                      Text(timeago.format(c.createdAt),
                                          style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
