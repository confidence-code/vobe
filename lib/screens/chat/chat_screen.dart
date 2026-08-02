import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/presence_service.dart';
import '../../services/wav_encoder.dart';
import '../../theme/app_theme.dart';
import '../../widgets/attachment_picker_sheet.dart';
import '../../widgets/file_message_bubble.dart';
import '../../widgets/forward_message_sheet.dart';
import '../../widgets/image_message_bubble.dart';
import '../../widgets/linkified_text.dart';
import '../../widgets/shared_post_bubble.dart';
import '../../widgets/video_message_bubble.dart';
import '../../widgets/voice_note_bubble.dart';

class ChatScreen extends StatefulWidget {
  final String partnerId;
  final String partnerName;
  const ChatScreen({super.key, required this.partnerId, required this.partnerName});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _service = ChatService();
  final _authService = AuthService();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();

  List<ChatMessage> _messages = [];
  RealtimeChannel? _channel;
  RealtimeChannel? _typingChannel;
  bool _loading = true;
  int _streak = 0;
  bool _partnerTyping = false;
  bool _amTyping = false;
  Timer? _typingIdleTimer;
  Timer? _partnerTypingClearTimer;

  ChatMessage? _replyingTo;
  ChatMessage? _editingMessage;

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
    _loadStreak();
    _channel = _service.subscribeToMessages(
      (row) {
        final msg = ChatMessage.fromMap(row);
        final myId = _authService.currentUserId;
        final isRelevant = (msg.senderId == widget.partnerId && msg.recipientId == myId) ||
            (msg.senderId == myId && msg.recipientId == widget.partnerId);
        if (isRelevant && mounted) {
          setState(() => _messages.add(msg));
          _scrollToBottom();
          _loadStreak();
          _service.markRead(widget.partnerId);
        }
      },
      onUpdate: (row) {
        final updated = ChatMessage.fromMap(row);
        if (!mounted) return;
        final index = _messages.indexWhere((m) => m.id == updated.id);
        if (index != -1) setState(() => _messages[index] = updated);
      },
    );
    _typingChannel = _service.subscribeToTyping(widget.partnerId, (isTyping) {
      if (!mounted) return;
      setState(() => _partnerTyping = isTyping);
      // Safety net: auto-clear if a "stopped typing" broadcast never
      // arrives (e.g. the partner's app closed mid-type).
      _partnerTypingClearTimer?.cancel();
      if (isTyping) {
        _partnerTypingClearTimer = Timer(const Duration(seconds: 5), () {
          if (mounted) setState(() => _partnerTyping = false);
        });
      }
    });
    _controller.addListener(_onComposerChanged);
  }

  /// Sends a "typing" broadcast while the user is actively composing, and
  /// a "stopped typing" broadcast ~2 seconds after they pause — same
  /// pattern WhatsApp uses.
  void _onComposerChanged() {
    if (_typingChannel == null) return;
    if (_controller.text.isNotEmpty && !_amTyping) {
      _amTyping = true;
      _service.sendTypingStatus(_typingChannel!, true);
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 2), () {
      if (_amTyping) {
        _amTyping = false;
        _service.sendTypingStatus(_typingChannel!, false);
      }
    });
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _typingChannel?.unsubscribe();
    _controller.removeListener(_onComposerChanged);
    _controller.dispose();
    _scrollController.dispose();
    _recordTimer?.cancel();
    _recordSub?.cancel();
    _typingIdleTimer?.cancel();
    _partnerTypingClearTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final messages = await _service.fetchMessages(widget.partnerId);
    await _service.markRead(widget.partnerId);
    if (mounted) {
      setState(() {
        _messages = messages;
        _loading = false;
      });
      _scrollToBottom();
    }
  }

  Future<void> _loadStreak() async {
    final streak = await _service.fetchStreak(widget.partnerId);
    if (mounted) setState(() => _streak = streak);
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

  ChatMessage? _findMessage(String? id) {
    if (id == null) return null;
    for (final m in _messages) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Short one-line description of a message for the quoted preview,
  /// since not every message type has plain text content.
  String _previewLabel(ChatMessage msg) {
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

  void _startReply(ChatMessage msg) {
    setState(() {
      _replyingTo = msg;
      _editingMessage = null;
    });
  }

  void _startEdit(ChatMessage msg) {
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

  void _openForwardSheet(ChatMessage msg) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ForwardMessageSheet(message: msg),
    );
  }

  void _showMessageActions(ChatMessage msg, {required bool isMe}) {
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
            ListTile(
              leading: const Icon(Icons.forward, color: AppColors.primaryPurple),
              title: const Text('Forward'),
              onTap: () {
                Navigator.of(context).pop();
                _openForwardSheet(msg);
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

  Future<void> _confirmDeleteMessage(ChatMessage msg) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This will delete it for both you and the recipient.'),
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
      // Restore it and let the user know if the delete failed server-side.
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

    if (_amTyping && _typingChannel != null) {
      _amTyping = false;
      _typingIdleTimer?.cancel();
      _service.sendTypingStatus(_typingChannel!, false);
    }

    if (_editingMessage != null) {
      final editing = _editingMessage!;
      _controller.clear();
      setState(() {
        final idx = _messages.indexWhere((m) => m.id == editing.id);
        if (idx != -1) {
          _messages[idx] = ChatMessage(
            id: editing.id,
            senderId: editing.senderId,
            recipientId: editing.recipientId,
            content: text,
            mediaUrl: editing.mediaUrl,
            messageType: editing.messageType,
            durationSeconds: editing.durationSeconds,
            sharedPostId: editing.sharedPostId,
            fileName: editing.fileName,
            fileSize: editing.fileSize,
            replyToId: editing.replyToId,
            editedAt: DateTime.now(),
            isRead: editing.isRead,
            createdAt: editing.createdAt,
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
    await _service.sendMessage(recipientId: widget.partnerId, content: text, replyToId: replyToId);
    _loadStreak();
  }

  Future<void> _startRecording() async {
    if (!await _recorder.hasPermission()) return;
    _pcmBuffer.clear();
    // Streaming raw PCM works identically on web and mobile, so recording
    // needs no temp file / dart:io at all.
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
        recipientId: widget.partnerId,
        messageType: 'voice',
        mediaUrl: url,
        durationSeconds: duration,
      );
      _loadStreak();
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
        recipientId: widget.partnerId,
        messageType: messageType,
        mediaUrl: url,
        fileName: attachment.kind == AttachmentKind.file ? attachment.fileName : null,
        fileSize: attachment.kind == AttachmentKind.file ? attachment.sizeBytes : null,
      );
      _loadStreak();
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

  @override
  Widget build(BuildContext context) {
    final myId = _authService.currentUserId;
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: ListenableBuilder(
          listenable: PresenceService.instance,
          builder: (context, _) {
            final online = PresenceService.instance.isOnline(widget.partnerId);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.partnerName),
                if (_partnerTyping)
                  const Text('typing...',
                      style: TextStyle(fontSize: 12, color: AppColors.primaryPurple, fontWeight: FontWeight.normal))
                else if (online)
                  const Text('Online', style: TextStyle(fontSize: 12, color: Color(0xFF3DD16A), fontWeight: FontWeight.normal)),
              ],
            );
          },
        ),
        actions: [
          if (_streak > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Row(
                  children: [
                    const Text('🔥', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 3),
                    Text('$_streak',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryPurple)),
                  ],
                ),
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
                      final repliedTo = _findMessage(msg.replyToId);

                      Widget bubble;
                      if (msg.messageType == 'image' && msg.mediaUrl != null) {
                        bubble = ImageMessageBubble(url: msg.mediaUrl!, isMe: isMe);
                      } else if (msg.messageType == 'video' && msg.mediaUrl != null) {
                        bubble = VideoMessageBubble(url: msg.mediaUrl!, isMe: isMe);
                      } else if (msg.messageType == 'file' && msg.mediaUrl != null) {
                        bubble = FileMessageBubble(
                          url: msg.mediaUrl!,
                          fileName: msg.fileName,
                          fileSize: msg.fileSize,
                          isMe: isMe,
                        );
                      } else if (msg.messageType == 'voice' && msg.mediaUrl != null) {
                        bubble = VoiceNoteBubble(
                          url: msg.mediaUrl!,
                          durationSeconds: msg.durationSeconds ?? 0,
                          isMe: isMe,
                        );
                      } else if (msg.messageType == 'post') {
                        bubble = SharedPostBubble(
                          sharedPostId: msg.sharedPostId,
                          thumbnailUrl: msg.mediaUrl,
                          caption: msg.content,
                          isMe: isMe,
                        );
                      } else {
                        bubble = Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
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
                              if (isMe)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    msg.isRead ? Icons.done_all : Icons.done,
                                    size: 14,
                                    color: msg.isRead ? Colors.lightBlueAccent : Colors.white70,
                                  ),
                                ),
                            ],
                          ),
                        );
                      }

                      return Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: () => _showMessageActions(msg, isMe: isMe),
                          child: Column(
                            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (repliedTo != null)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 2),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
                                  decoration: BoxDecoration(
                                    color: context.palette.tint.withOpacity(0.5),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border(
                                      left: BorderSide(color: AppColors.primaryPurple, width: 3),
                                    ),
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
