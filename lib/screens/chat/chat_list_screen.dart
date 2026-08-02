import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/group_service.dart';
import '../../services/presence_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_ring_avatar.dart';
import 'ai_assistant_screen.dart';
import 'chat_screen.dart';
import 'create_group_screen.dart';
import 'group_chat_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final _chatService = ChatService();
  final _authService = AuthService();
  final _groupService = GroupService();
  bool _loading = true;
  List<_ConversationPreview> _conversations = [];
  List<_GroupPreview> _groups = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await _chatService.fetchConversations();
    final myId = _authService.currentUserId;
    final previews = <_ConversationPreview>[];
    for (final row in raw) {
      final partnerId = row['sender_id'] == myId ? row['recipient_id'] as String : row['sender_id'] as String;
      final profile = await _authService.getProfile(partnerId);
      if (profile != null) {
        final type = row['message_type'] as String? ?? 'text';
        final preview = switch (type) {
          'voice' => '🎤 Voice note',
          'image' => '📷 Photo',
          'video' => '🎥 Video',
          'file' => '📎 ${row['file_name'] ?? 'File'}',
          _ => (row['content'] as String? ?? (row['media_url'] != null ? 'Sent media' : '')),
        };
        final streak = await _chatService.fetchStreak(partnerId);
        previews.add(_ConversationPreview(
          profile: profile,
          lastMessage: preview,
          time: DateTime.parse(row['created_at'] as String),
          streak: streak,
        ));
      }
    }

    final groups = await _groupService.fetchMyGroups();
    final lastMessages = await _groupService.fetchLastMessages(groups.map((g) => g.id).toList());
    final groupPreviews = groups.map((g) {
      final last = lastMessages[g.id];
      String preview;
      if (last == null) {
        preview = 'No messages yet';
      } else {
        preview = switch (last.messageType) {
          'voice' => '🎤 Voice note',
          'image' => '📷 Photo',
          'video' => '🎥 Video',
          'file' => '📎 ${last.fileName ?? 'File'}',
          _ => last.content ?? (last.mediaUrl != null ? 'Sent media' : ''),
        };
      }
      return _GroupPreview(
        group: g,
        lastMessage: preview,
        time: last?.createdAt ?? g.createdAt,
      );
    }).toList()
      ..sort((a, b) => b.time.compareTo(a.time));

    if (mounted) setState(() {
      _conversations = previews;
      _groups = groupPreviews;
      _loading = false;
    });
  }

  Future<void> _openCreateGroup() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final totalItems = _groups.length + _conversations.length;
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          IconButton(icon: const Icon(Icons.group_add_outlined), onPressed: _openCreateGroup, tooltip: 'New Group'),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'clear_all') _confirmClearAllChats();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'clear_all',
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 20),
                    SizedBox(width: 10),
                    Text('Clear all chats'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            leading: const CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.primaryPurple,
              child: Icon(Icons.auto_awesome, color: Colors.white),
            ),
            title: const Text('Vobe AI', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('Ask for caption ideas, post help, or just chat', style: TextStyle(color: context.palette.textMuted)),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AiAssistantScreen())),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                : totalItems == 0
                    ? Center(child: Text('No conversations yet', style: TextStyle(color: context.palette.textMuted)))
                    : RefreshIndicator(
                        color: AppColors.primaryPurple,
                        onRefresh: _load,
                        child: ListView.builder(
                          itemCount: totalItems,
                          itemBuilder: (context, i) {
                            if (i < _groups.length) {
                              final g = _groups[i];
                              return ListTile(
                          leading: CircleAvatar(
                            radius: 22,
                            backgroundColor: context.palette.tint,
                            backgroundImage: g.group.avatarUrl != null ? NetworkImage(g.group.avatarUrl!) : null,
                            child: g.group.avatarUrl == null
                                ? const Icon(Icons.groups, color: AppColors.primaryPurple)
                                : null,
                          ),
                          title: Text(g.group.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(g.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(timeago.format(g.time, locale: 'en_short'),
                              style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => GroupChatScreen(group: g.group)))
                              .then((_) => _load()),
                        );
                      }

                      final c = _conversations[i - _groups.length];
                      return Dismissible(
                        key: ValueKey(c.profile.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: Colors.red,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        confirmDismiss: (_) => _confirmDeleteConversation(c.profile.username),
                        onDismissed: (_) async {
                          await _chatService.clearConversation(c.profile.id);
                          setState(() => _conversations.removeAt(i - _groups.length));
                        },
                        child: ListTile(
                          leading: ListenableBuilder(
                            listenable: PresenceService.instance,
                            builder: (context, _) => StatusRingAvatar(
                              avatarUrl: c.profile.avatarUrl,
                              displayName: c.profile.displayName ?? c.profile.username,
                              radius: 22,
                              isOnline: PresenceService.instance.isOnline(c.profile.id),
                            ),
                          ),
                          title: Row(
                            children: [
                              Flexible(child: Text(c.profile.displayName ?? c.profile.username)),
                              if (c.streak > 0) ...[
                                const SizedBox(width: 6),
                                const Text('🔥', style: TextStyle(fontSize: 13)),
                                Text('${c.streak}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.primaryPurple)),
                              ],
                            ],
                          ),
                          subtitle: Text(c.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(timeago.format(c.time, locale: 'en_short'),
                              style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                partnerId: c.profile.id,
                                partnerName: c.profile.username,
                              ),
                            ),
                          ).then((_) => _load()),
                        ),
                      );
                    },
                  ),
                        ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDeleteConversation(String username) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: Text(
            'This removes your view of the chat with $username. It won\'t delete it for them.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _confirmClearAllChats() async {
    if (_conversations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No chats to clear.')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Clear all chats?'),
        content: const Text(
          'This clears your view of every conversation. It only affects your side — '
          'the people you were chatting with will still see their copy, and this does '
          "not delete or leave any group chats you're in.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear all', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _chatService.clearAllConversations();
      if (mounted) {
        setState(() => _conversations = []);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All chats cleared.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not clear chats: $e')),
        );
      }
    }
  }
}

class _ConversationPreview {
  final Profile profile;
  final String lastMessage;
  final DateTime time;
  final int streak;
  _ConversationPreview({
    required this.profile,
    required this.lastMessage,
    required this.time,
    this.streak = 0,
  });
}

class _GroupPreview {
  final GroupChat group;
  final String lastMessage;
  final DateTime time;
  _GroupPreview({required this.group, required this.lastMessage, required this.time});
}
