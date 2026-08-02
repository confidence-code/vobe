import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/post_service.dart';
import '../../services/story_service.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/post_card.dart';
import '../../widgets/add_story_sheet.dart';
import '../profile_screen_router.dart';
import '../chat/chat_list_screen.dart';
import '../story/story_viewer_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _service = PostService();
  final _storyService = StoryService();
  final _authService = AuthService();
  List<Post> _posts = [];
  List<MapEntry<Profile, List<Story>>> _storyGroups = [];
  bool _loading = true;
  String? _error;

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
      final results = await Future.wait([
        _service.fetchFeed(),
        _storyService.fetchStoriesFeed(),
      ]);
      final posts = results[0] as List<Post>;
      final stories = results[1] as List<MapEntry<Profile, List<Story>>>;
      if (mounted) setState(() {
        _posts = posts;
        _storyGroups = stories;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = 'Could not load feed: $e';
        _loading = false;
      });
    }
  }

  List<Story> get _myStories {
    final myId = _authService.currentUserId;
    final mine = _storyGroups.where((g) => g.key.id == myId);
    return mine.isEmpty ? [] : mine.first.value;
  }

  List<MapEntry<Profile, List<Story>>> get _otherStoryGroups {
    final myId = _authService.currentUserId;
    return _storyGroups.where((g) => g.key.id != myId).toList();
  }

  Future<void> _onTapMyStory() async {
    if (_myStories.isEmpty) {
      final added = await showAddStorySheet(context);
      if (added) _load();
      return;
    }
    final myGroup = _storyGroups.firstWhere((g) => g.key.id == _authService.currentUserId);
    // Include everyone else's stories too (not just your own) — so once
    // your story finishes, it naturally continues into the next person's
    // instead of closing back to the feed, matching WhatsApp's behavior.
    final allGroups = [myGroup, ..._otherStoryGroups];
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StoryViewerScreen(groups: allGroups)),
    );
    _load();
  }

  Future<void> _onTapAddStory() async {
    final added = await showAddStorySheet(context);
    if (added) _load();
  }

  Future<void> _onTapOtherStory(int index) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(groups: _otherStoryGroups, startGroupIndex: index),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: const Text('Vobe'),
        actions: [
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ChatListScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
            : _error != null
                ? ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 100, left: 24, right: 24),
                        child: Column(
                          children: [
                            Icon(Icons.wifi_off, color: context.palette.textMuted, size: 40),
                            const SizedBox(height: 12),
                            Text(_error!, textAlign: TextAlign.center,
                                style: TextStyle(color: context.palette.textMuted)),
                            const SizedBox(height: 16),
                            ElevatedButton(onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                padding: const EdgeInsets.symmetric(vertical: 12),
                children: [
                  _buildStoriesTray(),
                  if (_posts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 100),
                      child: Center(
                        child: Text('No posts yet. Follow friends or create your first post!',
                            style: TextStyle(color: context.palette.textMuted)),
                      ),
                    )
                  else
                    ..._posts.map((p) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: PostCard(
                            post: p,
                            onChanged: _load,
                            onAuthorTap: () => openProfile(context, p.userId),
                          ),
                        )),
                ],
              ),
      ),
    );
  }

  Widget _buildStoriesTray() {
    final myProfileEntry = _storyGroups.where((g) => g.key.id == _authService.currentUserId);
    final myProfile = myProfileEntry.isEmpty ? null : myProfileEntry.first.key;
    final others = _otherStoryGroups;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        height: 92,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            // "Your Story" — always first.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: GestureDetector(
                onTap: _onTapMyStory,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: _myStories.isNotEmpty
                              ? const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [AppColors.accentPurple, AppColors.primaryPurple, Color(0xFFFF9DE8)],
                                  ),
                                )
                              : null,
                          child: Container(
                            padding: EdgeInsets.all(_myStories.isNotEmpty ? 2 : 0),
                            decoration: _myStories.isNotEmpty
                                ? const BoxDecoration(shape: BoxShape.circle, color: Colors.white)
                                : null,
                            child: CircleAvatar(
                              radius: 28,
                              backgroundColor: context.palette.tint,
                              backgroundImage: myProfile?.avatarUrl != null ? NetworkImage(myProfile!.avatarUrl!) : null,
                              child: myProfile?.avatarUrl == null
                                  ? const Icon(Icons.person, color: AppColors.primaryPurple, size: 28)
                                  : null,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -2,
                          right: -2,
                          child: GestureDetector(
                            onTap: _onTapAddStory,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: AppColors.primaryPurple,
                                shape: BoxShape.circle,
                                border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2)),
                              ),
                              child: const Icon(Icons.add, color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 60,
                      child: Text('Your Story',
                          maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                    ),
                  ],
                ),
              ),
            ),
            // Everyone else's active stories.
            ...List.generate(others.length, (i) {
              final profile = others[i].key;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: GestureDetector(
                  onTap: () => _onTapOtherStory(i),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [AppColors.accentPurple, AppColors.primaryPurple, Color(0xFFFF9DE8)],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: context.palette.tint,
                            backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
                            child: profile.avatarUrl == null
                                ? const Icon(Icons.person, color: AppColors.primaryPurple)
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 60,
                        child: Text(profile.username,
                            maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: context.palette.textMuted)),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

}
