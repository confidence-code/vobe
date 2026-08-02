import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../models/models.dart';
import '../services/post_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../screens/profile_screen_router.dart';

class CommentSheet extends StatefulWidget {
  final String postId;
  const CommentSheet({super.key, required this.postId});

  @override
  State<CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<CommentSheet> {
  final _service = PostService();
  final _authService = AuthService();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<Comment> _comments = [];
  bool _loading = true;
  Comment? _replyingTo;
  Comment? _editingComment;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final comments = await _service.fetchComments(widget.postId);
    if (mounted) setState(() {
      _comments = comments;
      _loading = false;
    });
  }

  List<Comment> get _topLevel => _comments.where((c) => c.parentCommentId == null).toList();

  List<Comment> _repliesTo(String commentId) =>
      _comments.where((c) => c.parentCommentId == commentId).toList();

  void _startReply(Comment comment) {
    setState(() => _replyingTo = comment);
    _focusNode.requestFocus();
  }

  void _cancelReply() => setState(() => _replyingTo = null);

  void _startEdit(Comment comment) {
    setState(() {
      _editingComment = comment;
      _replyingTo = null;
      _controller.text = comment.content;
    });
    _focusNode.requestFocus();
  }

  void _cancelEdit() {
    setState(() {
      _editingComment = null;
      _controller.clear();
    });
  }

  Future<void> _deleteComment(Comment comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete comment?'),
        content: const Text('This can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _comments.removeWhere((c) => c.id == comment.id || c.parentCommentId == comment.id));
    await _service.deleteComment(comment.id);
  }

  void _showCommentOptions(Comment c) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(ctx);
                _startEdit(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(ctx);
                _deleteComment(c);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openAuthorProfile(Comment c) {
    Navigator.of(context).pop(); // close the sheet so the profile push isn't stacked on top of it
    openProfile(context, c.userId);
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (_editingComment != null) {
      final editing = _editingComment!;
      _controller.clear();
      setState(() => _editingComment = null);
      await _service.editComment(editing.id, text);
      _load();
      return;
    }
    _controller.clear();
    final parentId = _replyingTo?.parentCommentId ?? _replyingTo?.id;
    setState(() => _replyingTo = null);
    await _service.addComment(widget.postId, text, parentCommentId: parentId);
    _load();
  }

  Future<void> _toggleCommentLike(Comment comment) async {
    final wasLiked = comment.likedByMe;
    setState(() {
      final i = _comments.indexWhere((c) => c.id == comment.id);
      if (i != -1) {
        _comments[i] = Comment(
          id: comment.id,
          postId: comment.postId,
          userId: comment.userId,
          content: comment.content,
          createdAt: comment.createdAt,
          editedAt: comment.editedAt,
          author: comment.author,
          parentCommentId: comment.parentCommentId,
          likeCount: comment.likeCount + (wasLiked ? -1 : 1),
          likedByMe: !wasLiked,
        );
      }
    });
    await _service.toggleCommentLike(comment.id, wasLiked);
  }

  Widget _buildCommentTile(Comment c, {bool isReply = false}) {
    final isMine = c.userId == _authService.currentUserId;
    return GestureDetector(
      onLongPress: isMine ? () => _showCommentOptions(c) : null,
      child: Padding(
      padding: EdgeInsets.only(left: isReply ? 36 : 0, top: 8, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => _openAuthorProfile(c),
            child: CircleAvatar(
              radius: isReply ? 12 : 14,
              backgroundColor: context.palette.tint,
              backgroundImage: c.author?.avatarUrl != null ? NetworkImage(c.author!.avatarUrl!) : null,
              child: c.author?.avatarUrl == null
                  ? Icon(Icons.person, size: isReply ? 14 : 16, color: AppColors.primaryPurple)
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
                Row(
                  children: [
                    Text(timeago.format(c.createdAt),
                        style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                    if (c.editedAt != null) ...[
                      const SizedBox(width: 6),
                      Text('(edited)', style: TextStyle(fontSize: 11, color: context.palette.textMuted, fontStyle: FontStyle.italic)),
                    ],
                    const SizedBox(width: 14),
                    GestureDetector(
                      onTap: () => _startReply(c),
                      child: const Text('Reply',
                          style: TextStyle(fontSize: 11, color: AppColors.primaryPurple, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                if (!isReply)
                  ..._repliesTo(c.id).map((r) => _buildCommentTile(r, isReply: true)),
              ],
            ),
          ),
          Column(
            children: [
              GestureDetector(
                onTap: () => _toggleCommentLike(c),
                child: Icon(
                  c.likedByMe ? Icons.favorite : Icons.favorite_border,
                  size: 16,
                  color: c.likedByMe ? Colors.redAccent : context.palette.textMuted,
                ),
              ),
              if (c.likeCount > 0)
                Text('${c.likeCount}', style: TextStyle(fontSize: 10, color: context.palette.textMuted)),
            ],
          ),
        ],
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(
              color: context.palette.tint, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 12),
            const Text('Comments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                  : _topLevel.isEmpty
                      ? Center(child: Text('No comments yet. Be the first!', style: TextStyle(color: context.palette.textMuted)))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _topLevel.length,
                          itemBuilder: (context, i) => _buildCommentTile(_topLevel[i]),
                        ),
            ),
            if (_editingComment != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                color: context.palette.tint.withOpacity(0.4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Editing comment',
                          style: TextStyle(fontSize: 12, color: AppColors.primaryPurple)),
                    ),
                    GestureDetector(
                      onTap: _cancelEdit,
                      child: const Icon(Icons.close, size: 16, color: AppColors.primaryPurple),
                    ),
                  ],
                ),
              ),
            if (_replyingTo != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                color: context.palette.tint.withOpacity(0.4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Replying to ${_replyingTo!.author?.username ?? 'user'}',
                          style: const TextStyle(fontSize: 12, color: AppColors.primaryPurple)),
                    ),
                    GestureDetector(
                      onTap: _cancelReply,
                      child: const Icon(Icons.close, size: 16, color: AppColors.primaryPurple),
                    ),
                  ],
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        decoration: InputDecoration(
                          hintText: _editingComment != null
                              ? 'Edit your comment...'
                              : _replyingTo == null
                                  ? 'Add a comment...'
                                  : 'Write a reply...',
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(_editingComment != null ? Icons.check : Icons.send, color: AppColors.primaryPurple),
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
