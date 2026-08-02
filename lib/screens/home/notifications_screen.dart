import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../models/models.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../profile_screen_router.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _service = NotificationService();
  List<AppNotification> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.fetchNotifications();
    await _service.markAllRead();
    if (mounted) setState(() {
      _items = items;
      _loading = false;
    });
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'like':
        return Icons.favorite;
      case 'comment':
        return Icons.mode_comment;
      case 'follow':
        return Icons.person_add;
      default:
        return Icons.notifications;
    }
  }

  String _textFor(AppNotification n) {
    final name = n.actor?.username ?? 'Someone';
    switch (n.type) {
      case 'like':
        return '$name liked your post';
      case 'comment':
        return '$name commented on your post';
      case 'follow':
        return '$name started following you';
      default:
        return '$name sent you a notification';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(title: const Text('Notifications')),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
            : _items.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 120),
                      Center(child: Text('No notifications yet', style: TextStyle(color: context.palette.textMuted))),
                    ],
                  )
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (context, i) {
                      final n = _items[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: context.palette.tint,
                          child: Icon(_iconFor(n.type), color: AppColors.primaryPurple, size: 20),
                        ),
                        title: Text(_textFor(n)),
                        subtitle: Text(timeago.format(n.createdAt)),
                        onTap: () => openProfile(context, n.actorId),
                      );
                    },
                  ),
      ),
    );
  }
}
