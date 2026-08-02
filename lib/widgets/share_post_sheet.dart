import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/post_service.dart';
import '../theme/app_theme.dart';

/// Bottom sheet shown when a user taps the share icon on a post.
/// Offers the OS share sheet (WhatsApp, etc.) up top, and a scrollable
/// "Send to" list of the user's followers/following below for in-app
/// sharing straight into a chat.
class SharePostSheet extends StatefulWidget {
  final Post post;
  final Future<void> Function() onShareExternal;

  const SharePostSheet({super.key, required this.post, required this.onShareExternal});

  @override
  State<SharePostSheet> createState() => _SharePostSheetState();
}

class _SharePostSheetState extends State<SharePostSheet> {
  final _postService = PostService();
  final _chatService = ChatService();
  List<Profile> _targets = [];
  bool _loading = true;
  final Set<String> _sending = {};
  final Set<String> _sent = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final targets = await _postService.fetchShareTargets();
    if (mounted) setState(() {
      _targets = targets;
      _loading = false;
    });
  }

  Future<void> _sendTo(Profile profile) async {
    if (_sending.contains(profile.id) || _sent.contains(profile.id)) return;
    setState(() => _sending.add(profile.id));
    try {
      final post = widget.post;
      await _chatService.sendMessage(
        recipientId: profile.id,
        messageType: 'post',
        sharedPostId: post.id,
        mediaUrl: post.thumbnailUrl ?? post.mediaUrl,
        content: post.caption,
      );
      await _postService.sharePost(post.id);
      if (mounted) {
        setState(() {
          _sending.remove(profile.id);
          _sent.add(profile.id);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending.remove(profile.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Share', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: context.palette.tint,
                child: const Icon(Icons.ios_share, color: AppColors.primaryPurple),
              ),
              title: const Text('Share to...'),
              subtitle: const Text('WhatsApp, Messages, and other apps'),
              onTap: () async {
                Navigator.of(context).pop();
                await widget.onShareExternal();
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Send to', style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.textMuted)),
              ),
            ),
            SizedBox(
              height: 320,
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                  : _targets.isEmpty
                      ? Center(
                          child: Text(
                            'Follow people or gain followers to send posts directly in chat.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: context.palette.textMuted),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _targets.length,
                          itemBuilder: (context, index) {
                            final profile = _targets[index];
                            final isSending = _sending.contains(profile.id);
                            final isSent = _sent.contains(profile.id);
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: context.palette.tint,
                                backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
                                child: profile.avatarUrl == null
                                    ? Text((profile.displayName ?? profile.username)[0].toUpperCase())
                                    : null,
                              ),
                              title: Text(profile.displayName ?? profile.username),
                              subtitle: Text('@${profile.username}', style: TextStyle(color: context.palette.textMuted)),
                              trailing: isSent
                                  ? const Icon(Icons.check_circle, color: AppColors.primaryPurple)
                                  : SizedBox(
                                      width: 72,
                                      child: OutlinedButton(
                                        onPressed: isSending ? null : () => _sendTo(profile),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.primaryPurple,
                                          side: const BorderSide(color: AppColors.primaryPurple),
                                          padding: EdgeInsets.zero,
                                        ),
                                        child: isSending
                                            ? const SizedBox(
                                                height: 14, width: 14,
                                                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple),
                                              )
                                            : const Text('Send'),
                                      ),
                                    ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
