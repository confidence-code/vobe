import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../services/presence_service.dart';
import '../../services/status_service.dart';
import '../../services/theme_controller.dart';
import '../../services/error_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_ring_avatar.dart';
import '../../widgets/photo_viewer_screen.dart';
import '../community_rules_screen.dart';
import '../feedback_screen.dart';
import '../../widgets/set_status_sheet.dart';
import '../../widgets/report_user_sheet.dart';
import '../chat/chat_screen.dart';
import '../post/post_detail_screen.dart';
import '../auth/login_screen.dart';
import 'edit_profile_screen.dart';
import '../settings/privacy_settings_screen.dart';
import 'saved_posts_screen.dart';

class ProfileScreen extends StatefulWidget {
  final String userId;
  const ProfileScreen({super.key, required this.userId});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthService();
  final _posts = PostService();
  final _statusService = StatusService();
  Profile? _profile;
  List<Post> _userPosts = [];
  int _followers = 0;
  int _following = 0;
  bool _isFollowing = false;
  bool _loading = true;
  UserStatus? _status;
  String? _error;

  bool get _isMe => widget.userId == _auth.currentUserId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // These 6 queries don't depend on each other, so run them all at
      // once instead of one-after-another — cuts load time roughly 6x.
      final results = await Future.wait([
        _auth.getProfile(widget.userId),
        _posts.fetchUserPosts(widget.userId),
        _posts.followerCount(widget.userId),
        _posts.followingCount(widget.userId),
        _isMe ? Future.value(false) : _posts.isFollowing(widget.userId),
        _statusService.getStatus(widget.userId),
      ]);
      if (mounted) {
        setState(() {
          _profile = results[0] as Profile?;
          _userPosts = results[1] as List<Post>;
          _followers = results[2] as int;
          _following = results[3] as int;
          _isFollowing = results[4] as bool;
          _status = results[5] as UserStatus?;
          _loading = false;
        });
      }
    } catch (e) {
      if (await handleIfSessionExpired(e)) return;
      if (mounted) {
        setState(() {
          _error = 'Could not load profile: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _openSetStatus() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => const SetStatusSheet(),
    );
    if (changed == true) _load();
  }

  Future<void> _toggleFollow() async {
    setState(() => _isFollowing = !_isFollowing);
    if (_isFollowing) {
      await _posts.followUser(widget.userId);
    } else {
      await _posts.unfollowUser(widget.userId);
    }
    _load();
  }

  Future<void> _openAppearance() async {
    final controller = context.read<ThemeController>();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return SafeArea(
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              Widget option(ThemeMode mode, String label, IconData icon) {
                final selected = controller.themeMode == mode;
                return ListTile(
                  leading: Icon(icon, color: selected ? AppColors.primaryPurple : context.palette.textMuted),
                  title: Text(label),
                  trailing: selected ? const Icon(Icons.check, color: AppColors.primaryPurple) : null,
                  onTap: () => controller.setThemeMode(mode),
                );
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Appearance', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                  option(ThemeMode.system, 'System default', Icons.brightness_auto_outlined),
                  option(ThemeMode.light, 'Light', Icons.light_mode_outlined),
                  option(ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _signOut() async {
    await PresenceService.instance.stop();
    await _auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _openReportSheet() async {
    final reported = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ReportUserSheet(reportedUserId: widget.userId),
    );
    if (reported == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report sent. Thanks for helping keep Vobe safe.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple)),
      );
    }
    if (_error != null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(title: const Text('Profile')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off, color: context.palette.textMuted, size: 40),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.palette.textMuted)),
                const SizedBox(height: 16),
                ElevatedButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_profile?.username ?? 'Profile'),
        actions: _isMe
            ? [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    if (_profile == null) return;
                    final changed = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(builder: (_) => EditProfileScreen(profile: _profile!)),
                    );
                    if (changed == true) _load();
                  },
                ),
                IconButton(icon: const Icon(Icons.dark_mode_outlined), onPressed: _openAppearance),
                IconButton(
                  icon: const Icon(Icons.bookmark_border),
                  tooltip: 'Saved',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SavedPostsScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.lock_outline),
                  tooltip: 'Privacy',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacySettingsScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.shield_outlined),
                  tooltip: 'Community Rules',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CommunityRulesScreen()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.feedback_outlined),
                  tooltip: 'Send Feedback',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const FeedbackScreen()),
                  ),
                ),
                IconButton(icon: const Icon(Icons.logout), onPressed: _signOut),
              ]
            : [
                IconButton(
                  icon: const Icon(Icons.flag_outlined),
                  tooltip: 'Report',
                  onPressed: _openReportSheet,
                ),
              ],
      ),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                ListenableBuilder(
                  listenable: PresenceService.instance,
                  builder: (context, _) => StatusRingAvatar(
                    avatarUrl: _profile?.avatarUrl,
                    displayName: _profile?.displayName ?? _profile?.username ?? 'User',
                    status: _status,
                    radius: 40,
                    isOnline: PresenceService.instance.isOnline(widget.userId),
                    onTap: _profile?.avatarUrl == null
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PhotoViewerScreen(imageUrl: _profile!.avatarUrl!),
                                fullscreenDialog: true,
                              ),
                            ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _statColumn('${_userPosts.length}', 'Posts'),
                      _statColumn('$_followers', 'Followers'),
                      _statColumn('$_following', 'Following'),
                    ],
                  ),
                ),
              ],
            ),
            if (_isMe) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openSetStatus,
                icon: Text(_status?.emoji ?? '✨', style: const TextStyle(fontSize: 16)),
                label: Text(_status == null ? 'Set your vibe' : 'Update your vibe'),
              ),
            ],
            const SizedBox(height: 16),
            Text(_profile?.displayName ?? _profile?.username ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            if (_profile?.nickname != null && _profile!.nickname!.isNotEmpty)
              Text('"${_profile!.nickname}"',
                  style: const TextStyle(color: AppColors.primaryPurple, fontSize: 13, fontStyle: FontStyle.italic)),
            if (_profile?.bio != null && _profile!.bio!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_profile!.bio!, style: TextStyle(color: context.palette.textMuted)),
            ],
            const SizedBox(height: 16),
            if (!_isMe)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _toggleFollow,
                      style: _isFollowing
                          ? ElevatedButton.styleFrom(
                              backgroundColor: context.palette.tint,
                              foregroundColor: AppColors.primaryPurple)
                          : null,
                      child: Text(_isFollowing ? 'Following' : 'Follow'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            partnerId: widget.userId,
                            partnerName: _profile?.username ?? 'user',
                          ),
                        ),
                      ),
                      child: const Text('Message'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 8),
            _userPosts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: Text('No posts yet', style: TextStyle(color: context.palette.textMuted))),
                  )
                : GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 4,
                    ),
                    itemCount: _userPosts.length,
                    itemBuilder: (context, i) {
                      final post = _userPosts[i];
                      return GestureDetector(
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => PostDetailScreen(post: post)),
                          );
                          _load();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.palette.tint,
                            borderRadius: BorderRadius.circular(6),
                            image: DecorationImage(
                              image: NetworkImage(post.thumbnailUrl ?? post.mediaUrl),
                              fit: BoxFit.cover,
                            ),
                          ),
                          child: post.mediaType == 'video'
                              ? const Align(
                                  alignment: Alignment.topRight,
                                  child: Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.play_circle_fill, color: Colors.white, size: 18),
                                  ),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  Widget _statColumn(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        Text(label, style: TextStyle(color: context.palette.textMuted, fontSize: 12)),
      ],
    );
  }
}
