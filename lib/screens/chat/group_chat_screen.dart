import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/group_service.dart';
import '../../services/wav_encoder.dart';
import '../../theme/app_theme.dart';
import '../../widgets/attachment_picker_sheet.dart';
import '../../widgets/file_message_bubble.dart';
import '../../widgets/image_message_bubble.dart';
import '../../widgets/linkified_text.dart';
import '../../widgets/shared_post_bubble.dart';
import '../../widgets/video_message_bubble.dart';
import '../../widgets/voice_note_bubble.dart';
import '../profile_screen_router.dart';
import 'group_members_screen.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupChat group;
  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _service = GroupService();
  final _authService = AuthService();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();

  List<GroupMessage> _messages = [];
  RealtimeChannel? _channel;
  bool _loading = true;

  GroupMessage? _replyingTo;
  GroupMessage? _editingMessage;

  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  StreamSubscription<Uint8List>? _recordSub;
  final List<int> _pcmBuffer = [];
  static const _sampleRate = 16000;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = _service.subscribeToGroupMessages(
      widget.group.id,
      (row) {
        final msg = GroupMessage.fromMap(row);
        if (mounted) {
          setState(() => _messages.add(msg));
          _scrollToBottom();
        }
      },
      onUpdate: (row) {
        final updated = GroupMessage.fromMap(row);
        if (!mounted) return;
        final index = _messages.indexWhere((m) => m.id == updated.id);
        if (index != -1) setState(() => _messages[index] = updated);
      },
    );
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _controller.dispose();
    _scrollController.dispose();
    _recordTimer?.cancel();
    _recordSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final messages = await _service.fetchMessages(widget.group.id);
    if (mounted) {
      setState(() {
        _messages = messages;
        _loading = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  GroupMessage? _findMessage(String? id) {
    if (id == null) return null;
    for (final m in _messages) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Short one-line description of a message for the quoted preview.
  String _previewLabel(GroupMessage msg) {
    switch (msg.messageType) {
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Video';
      case 'file':
        return '📎 ${msg.fileName ?? 'File'}';
      case 'voice':
        return '🎤 Voice message';
      case 'post':
        return '🔗 Shared post';
      default:
        return msg.content ?? '';
    }
  }

  void _startReply(GroupMessage msg) {
    setState(() {
      _replyingTo = msg;
      _editingMessage = null;
    });
  }

  void _startEdit(GroupMessage msg) {
    setState(() {
      _editingMessage = msg;
      _replyingTo = null;
      _controller.text = msg.content ?? '';
      _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    });
  }

  void _cancelComposerContext() {
    setState(() {
      _replyingTo = null;
      _editingMessage = null;
      _controller.clear();
    });
  }

  void _showMessageActions(GroupMessage msg, {required bool isMe}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply, color: AppColors.primaryPurple),
              title: const Text('Reply'),
              onTap: () {
                Navigator.of(context).pop();
                _startReply(msg);
              },
            ),
            if (isMe && msg.messageType == 'text')
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: AppColors.primaryPurple),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.of(context).pop();
                  _startEdit(msg);
                },
              ),
            if (isMe)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Delete', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.of(context).pop();
                  _confirmDeleteMessage(msg);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteMessage(GroupMessage msg) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This will delete it for everyone in the group.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _messages.removeWhere((m) => m.id == msg.id));
    try {
      await _service.deleteMessage(msg.id);
    } catch (e) {
      if (mounted) {
        setState(() => _messages.add(msg));
        _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete message: $e')),
        );
      }
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    if (_editingMessage != null) {
      final editing = _editingMessage!;
      _controller.clear();
      setState(() {
        final idx = _messages.indexWhere((m) => m.id == editing.id);
        if (idx != -1) {
          _messages[idx] = GroupMessage(
            id: editing.id,
            groupId: editing.groupId,
            senderId: editing.senderId,
            content: text,
            mediaUrl: editing.mediaUrl,
            messageType: editing.messageType,
            durationSeconds: editing.durationSeconds,
            sharedPostId: editing.sharedPostId,
            fileName: editing.fileName,
            fileSize: editing.fileSize,
            replyToId: editing.replyToId,
            editedAt: DateTime.now(),
            createdAt: editing.createdAt,
            sender: editing.sender,
          );
        }
        _editingMessage = null;
      });
      try {
        await _service.editMessage(editing.id, text);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save edit: $e')),
          );
        }
      }
      return;
    }

    final replyToId = _replyingTo?.id;
    _controller.clear();
    setState(() => _replyingTo = null);
    await _service.sendMessage(groupId: widget.group.id, content: text, replyToId: replyToId);
  }

  Future<void> _startRecording() async {
    if (!await _recorder.hasPermission()) return;
    _pcmBuffer.clear();
    final stream = await _recorder.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: _sampleRate, numChannels: 1),
    );
    _recordSub = stream.listen((chunk) => _pcmBuffer.addAll(chunk));
    setState(() {
      _isRecording = true;
      _recordSeconds = 0;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _recordSeconds++);
    });
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    await _recordSub?.cancel();
    await _recorder.stop();
    _pcmBuffer.clear();
    setState(() => _isRecording = false);
  }

  Future<void> _stopAndSendRecording() async {
    _recordTimer?.cancel();
    await _recordSub?.cancel();
    await _recorder.stop();
    final duration = _recordSeconds;
    setState(() => _isRecording = false);
    if (_pcmBuffer.isEmpty || duration < 1) return;
    try {
      final wavBytes = pcmToWav(_pcmBuffer, sampleRate: _sampleRate, numChannels: 1);
      final url = await _service.uploadVoiceNote(wavBytes, ext: 'wav');
      await _service.sendMessage(
        groupId: widget.group.id,
        messageType: 'voice',
        mediaUrl: url,
        durationSeconds: duration,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send voice note: $e')),
        );
      }
    }
  }

  bool _sendingAttachment = false;

  Future<void> _pickAndSendAttachment() async {
    final attachment = await showAttachmentPicker(context);
    if (attachment == null) return;

    setState(() => _sendingAttachment = true);
    try {
      final url = await _service.uploadChatMedia(attachment.bytes, ext: attachment.ext);
      final messageType = switch (attachment.kind) {
        AttachmentKind.image => 'image',
        AttachmentKind.video => 'video',
        AttachmentKind.file => 'file',
      };
      await _service.sendMessage(
        groupId: widget.group.id,
        messageType: messageType,
        mediaUrl: url,
        fileName: attachment.kind == AttachmentKind.file ? attachment.fileName : null,
        fileSize: attachment.kind == AttachmentKind.file ? attachment.sizeBytes : null,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send attachment: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingAttachment = false);
    }
  }

  /// Wraps [bubble] with the sender-name row (for other people's messages),
  /// the quoted-reply preview (if this message was a reply), and long-press
  /// support for reply/edit/delete — shared by every message-type branch.
  Widget _wrapBubble(GroupMessage msg, Widget bubble, {required bool isMe}) {
    final repliedTo = _findMessage(msg.replyToId);
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageActions(msg, isMe: isMe),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 2),
                child: GestureDetector(
                  onTap: () => openProfile(context, msg.senderId),
                  child: Text(
                    msg.sender?.username ?? 'user',
                    style: TextStyle(fontSize: 11, color: context.palette.textMuted),
                  ),
                ),
              ),
            if (repliedTo != null)
              Container(
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
                decoration: BoxDecoration(
                  color: context.palette.tint.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: AppColors.primaryPurple, width: 3)),
                ),
                child: Text(
                  _previewLabel(repliedTo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.palette.textMuted),
                ),
              ),
            bubble,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myId = _authService.currentUserId;
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: Text(widget.group.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => GroupMembersScreen(group: widget.group)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final msg = _messages[i];
                      final isMe = msg.senderId == myId;

                      if ((msg.messageType == 'image' || msg.messageType == 'video' || msg.messageType == 'file') &&
                          msg.mediaUrl != null) {
                        Widget bubble;
                        if (msg.messageType == 'image') {
                          bubble = ImageMessageBubble(url: msg.mediaUrl!, isMe: isMe);
                        } else if (msg.messageType == 'video') {
                          bubble = VideoMessageBubble(url: msg.mediaUrl!, isMe: isMe);
                        } else {
                          bubble = FileMessageBubble(
                            url: msg.mediaUrl!,
                            fileName: msg.fileName,
                            fileSize: msg.fileSize,
                            isMe: isMe,
                          );
                        }
                        return _wrapBubble(msg, bubble, isMe: isMe);
                      }

                      if (msg.messageType == 'voice' && msg.mediaUrl != null) {
                        return _wrapBubble(
                          msg,
                          VoiceNoteBubble(url: msg.mediaUrl!, durationSeconds: msg.durationSeconds ?? 0, isMe: isMe),
                          isMe: isMe,
                        );
                      }

                      if (msg.messageType == 'post') {
                        return _wrapBubble(
                          msg,
                          SharedPostBubble(
                            sharedPostId: msg.sharedPostId,
                            thumbnailUrl: msg.mediaUrl,
                            caption: msg.content,
                            isMe: isMe,
                          ),
                          isMe: isMe,
                        );
                      }

                      return _wrapBubble(
                        msg,
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
                          decoration: BoxDecoration(
                            color: isMe ? AppColors.primaryPurple : context.palette.tint,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LinkifiedText(
                                msg.content ?? '',
                                style: TextStyle(color: isMe ? Colors.white : context.palette.textPrimary),
                              ),
                              if (msg.editedAt != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'edited',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isMe ? Colors.white70 : context.palette.textMuted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        isMe: isMe,
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyingTo != null || _editingMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: context.palette.tint.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border(left: BorderSide(color: AppColors.primaryPurple, width: 3)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _editingMessage != null ? 'Editing message' : 'Replying to',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: AppColors.primaryPurple,
                                  ),
                                ),
                                Text(
                                  _previewLabel(_editingMessage ?? _replyingTo!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, color: context.palette.textMuted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: _cancelComposerContext,
                          ),
                        ],
                      ),
                    ),
                  _isRecording
                      ? Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                              onPressed: _cancelRecording,
                            ),
                            const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 14),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Recording... ${_recordSeconds}s',
                                  style: TextStyle(color: context.palette.textMuted)),
                            ),
                            CircleAvatar(
                              backgroundColor: AppColors.primaryPurple,
                              child: IconButton(
                                icon: const Icon(Icons.send, color: Colors.white, size: 18),
                                onPressed: _stopAndSendRecording,
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                decoration: const InputDecoration(hintText: 'Message...'),
                                onSubmitted: (_) => _send(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: _sendingAttachment
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple),
                                    )
                                  : const Icon(Icons.attach_file, color: AppColors.primaryPurple),
                              onPressed: _sendingAttachment ? null : _pickAndSendAttachment,
                            ),
                            IconButton(
                              icon: const Icon(Icons.mic_none, color: AppColors.primaryPurple),
                              onPressed: _startRecording,
                            ),
                            CircleAvatar(
                              backgroundColor: AppColors.primaryPurple,
                              child: IconButton(
                                icon: Icon(
                                  _editingMessage != null ? Icons.check : Icons.send,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                onPressed: _send,
                              ),
                            ),
                          ],
                        ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
