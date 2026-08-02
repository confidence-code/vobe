import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/post_service.dart';
import '../theme/app_theme.dart';

/// Bottom sheet for forwarding an existing message (text, photo, video,
/// file, voice note, or shared post) to one or more other users. Reuses
/// the same "Send to" follower/following list as [SharePostSheet].
class ForwardMessageSheet extends StatefulWidget {
  final ChatMessage message;

  const ForwardMessageSheet({super.key, required this.message});

  @override
  State<ForwardMessageSheet> createState() => _ForwardMessageSheetState();
}

class _ForwardMessageSheetState extends State<ForwardMessageSheet> {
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

  Future<void> _forwardTo(Profile profile) async {
    if (_sending.contains(profile.id) || _sent.contains(profile.id)) return;
    setState(() => _sending.add(profile.id));
    try {
      final msg = widget.message;
      await _chatService.sendMessage(
        recipientId: profile.id,
        content: msg.content,
        mediaUrl: msg.mediaUrl,
        messageType: msg.messageType,
        durationSeconds: msg.durationSeconds,
        sharedPostId: msg.sharedPostId,
        fileName: msg.fileName,
        fileSize: msg.fileSize,
      );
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
          SnackBar(content: Text('Could not forward: $e')),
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
                child: Text('Forward to', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
            const Divider(height: 1),
            SizedBox(
              height: 360,
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                  : _targets.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Follow people or gain followers to forward messages directly.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: context.palette.textMuted),
                            ),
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
                                        onPressed: isSending ? null : () => _forwardTo(profile),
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
