import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../models/models.dart';
import '../../services/story_download/story_download.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../services/story_service.dart';
import '../../widgets/no_internet_placeholder.dart';
import '../../widgets/story_poll_sticker.dart';
import '../../widgets/story_comment_sheet.dart';
import '../../widgets/story_viewers_sheet.dart';
import '../home/profile_screen.dart';

/// Full-screen story viewer. [groups] is every person's story group (each
/// person's stories shown in order), [startGroupIndex] is which person to
/// open on first.
class StoryViewerScreen extends StatefulWidget {
  final List<MapEntry<Profile, List<Story>>> groups;
  final int startGroupIndex;

  const StoryViewerScreen({super.key, required this.groups, this.startGroupIndex = 0});

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> with SingleTickerProviderStateMixin {
  static const _storyDuration = Duration(seconds: 5);

  late List<MapEntry<Profile, List<Story>>> _groups;
  late int _groupIndex;
  int _storyIndex = 0;
  late final AnimationController _progressController;
  late final PageController _pageController;
  VideoPlayerController? _videoController;

  final _authService = AuthService();
  final _postService = PostService();
  final _storyService = StoryService();

  final Map<String, bool> _followState = {};
  final Set<String> _followBusy = {};
  bool _downloading = false;
  bool _liked = false;
  int _likeCount = 0;
  final _replyController = TextEditingController();
  final _replyFocusNode = FocusNode();

  List<Story> get _currentStories => _groups[_groupIndex].value;
  Story get _currentStory => _currentStories[_storyIndex];

  @override
  void initState() {
    super.initState();
    _groups = widget.groups;
    _groupIndex = widget.startGroupIndex.clamp(0, _groups.length - 1);
    _pageController = PageController(initialPage: _groupIndex);
    _progressController = AnimationController(vsync: this, duration: _storyDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _startStory();
    _ensureFollowStateLoaded(_groups[_groupIndex].key);
    // Pause the story's auto-advance timer while the reply box is
    // focused, so typing a reply doesn't get cut off mid-sentence.
    _replyFocusNode.addListener(_onReplyFocusChange);
  }

  void _onReplyFocusChange() {
    if (_replyFocusNode.hasFocus) {
      _progressController.stop();
      _videoController?.pause();
    } else {
      _progressController.forward();
      _videoController?.play();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    _pageController.dispose();
    _videoController?.dispose();
    _replyFocusNode.removeListener(_onReplyFocusChange);
    _replyFocusNode.dispose();
    _replyController.dispose();
    super.dispose();
  }

  void _startStory() {
    _videoController?.dispose();
    _videoController = null;
    _progressController.stop();
    _progressController.reset();

    final story = _currentStory;
    _storyService.recordView(story.id);
    _liked = story.likedByMe;
    _likeCount = story.likeCount;
    _replyController.clear();

    if (story.mediaType == 'video') {
      _videoController = VideoPlayerController.networkUrl(Uri.parse(story.mediaUrl))
        ..initialize().then((_) {
          if (!mounted) return;
          setState(() {});
          final duration = _videoController!.value.duration;
          _progressController.duration = duration > Duration.zero ? duration : _storyDuration;
          _videoController!.play();
          _progressController.forward();
        });
    } else {
      _progressController.duration = _storyDuration;
      _progressController.forward();
    }
  }

  void _next() {
    if (_storyIndex < _currentStories.length - 1) {
      setState(() => _storyIndex++);
      _startStory();
    } else if (_groupIndex < _groups.length - 1) {
      _pageController.animateToPage(_groupIndex + 1,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _previous() {
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _startStory();
    } else if (_groupIndex > 0) {
      _pageController.animateToPage(_groupIndex - 1,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _onPageChanged(int index) {
    setState(() {
      _groupIndex = index;
      _storyIndex = 0;
    });
    _startStory();
    _ensureFollowStateLoaded(_groups[index].key);
  }

  Future<void> _ensureFollowStateLoaded(Profile profile) async {
    if (profile.id == _authService.currentUserId) return;
    if (_followState.containsKey(profile.id)) return;
    final following = await _postService.isFollowing(profile.id);
    if (mounted) setState(() => _followState[profile.id] = following);
  }

  Future<void> _toggleFollow(Profile profile) async {
    final current = _followState[profile.id];
    if (current == null || _followBusy.contains(profile.id)) return;
    setState(() {
      _followBusy.add(profile.id);
      _followState[profile.id] = !current;
    });
    try {
      if (!current) {
        await _postService.followUser(profile.id);
      } else {
        await _postService.unfollowUser(profile.id);
      }
    } catch (_) {
      if (mounted) setState(() => _followState[profile.id] = current);
    } finally {
      if (mounted) setState(() => _followBusy.remove(profile.id));
    }
  }

  Widget _buildFollowButton(Profile profile) {
    final following = _followState[profile.id];
    if (following == null) return const SizedBox.shrink();
    final busy = _followBusy.contains(profile.id);
    return GestureDetector(
      onTap: busy ? null : () => _toggleFollow(profile),
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: following ? Colors.transparent : Colors.white,
          border: Border.all(color: Colors.white),
          borderRadius: BorderRadius.circular(20),
        ),
        child: busy
            ? const SizedBox(
                height: 14,
                width: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(
                following ? 'Following' : 'Follow',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: following ? Colors.white : Colors.black,
                ),
              ),
      ),
    );
  }

  Future<void> _downloadCurrentStory() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    final messenger = ScaffoldMessenger.of(context);
    final story = _currentStory;
    final error = await downloadStoryMedia(
      url: story.mediaUrl,
      mediaType: story.mediaType,
      id: story.id,
    );
    if (mounted) {
      setState(() => _downloading = false);
      messenger.showSnackBar(SnackBar(content: Text(error ?? 'Saved!')));
    }
  }

  Future<void> _deleteCurrentStory() async {
    final story = _currentStory;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete story?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _storyService.deleteStory(story.id);
    if (!mounted) return;
    setState(() {
      _currentStories.removeAt(_storyIndex);
      if (_currentStories.isEmpty) {
        _groups.removeAt(_groupIndex);
        if (_groups.isEmpty) {
          Navigator.of(context).pop();
          return;
        }
        if (_groupIndex >= _groups.length) _groupIndex = _groups.length - 1;
        _storyIndex = 0;
      } else if (_storyIndex >= _currentStories.length) {
        _storyIndex = _currentStories.length - 1;
      }
    });
    _startStory();
  }

  void _openAuthorProfile(Profile profile) {
    _progressController.stop();
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ProfileScreen(userId: profile.id)))
        .then((_) => _progressController.forward());
  }

  Color _parseCaptionColor(String? hex) {
    if (hex == null) return Colors.white;
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return Colors.white;
    return Color(0xFF000000 | value);
  }

  Widget _avatarFallback(Profile profile) {
    return CircleAvatar(
      radius: 40,
      backgroundColor: Colors.white24,
      backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
      child: profile.avatarUrl == null ? const Icon(Icons.person, color: Colors.white, size: 40) : null,
    );
  }

  Widget _buildInactivePreview(int index) {
    final group = _groups[index];
    final story = group.value.first;
    return Container(
      color: Colors.black,
      child: Center(
        child: story.mediaType == 'image'
            ? Image.network(
                story.mediaUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => _avatarFallback(group.key),
              )
            : _avatarFallback(group.key),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _buildTopAppBar(),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _groups.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) {
          if (index != _groupIndex) return _buildInactivePreview(index);
          return _buildActiveStoryPage();
        },
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar() {
    final profile = _groups[_groupIndex].key;
    final isMine = profile.id == _authService.currentUserId;

    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: 12,
      title: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openAuthorProfile(profile),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.white24,
              backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
              child: profile.avatarUrl == null ? const Icon(Icons.person, color: Colors.white, size: 18) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(profile.displayName ?? profile.username,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
      actions: [
        if (!isMine) _buildFollowButton(profile),
        IconButton(
          icon: _downloading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.download_outlined, color: Colors.white),
          onPressed: _downloading ? null : _downloadCurrentStory,
          tooltip: 'Save to device',
        ),
        if (isMine)
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white),
            onPressed: _deleteCurrentStory,
          ),
        IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: List.generate(_currentStories.length, (i) {
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  height: 3,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedBuilder(
                      animation: _progressController,
                      builder: (context, _) {
                        double value = 0;
                        if (i < _storyIndex) {
                          value = 1;
                        } else if (i == _storyIndex) {
                          value = _progressController.value;
                        }
                        return FractionallySizedBox(
                          widthFactor: value,
                          child: Container(color: Colors.white, height: 3),
                        );
                      },
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveStoryPage() {
    final profile = _groups[_groupIndex].key;
    final isMine = profile.id == _authService.currentUserId;

    return GestureDetector(
      onTapUp: (details) {
        final width = MediaQuery.of(context).size.width;
        if (details.globalPosition.dx < width / 3) {
          _previous();
        } else {
          _next();
        }
      },
      onLongPressStart: (_) {
        _progressController.stop();
        _videoController?.pause();
      },
      onLongPressEnd: (_) {
        _progressController.forward();
        _videoController?.play();
      },
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) > 200) {
          Navigator.of(context).pop();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),
          Center(
            child: _currentStory.mediaType == 'video'
                ? (_videoController != null && _videoController!.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: _videoController!.value.aspectRatio,
                        child: VideoPlayer(_videoController!),
                      )
                    : const CircularProgressIndicator(color: Colors.white))
                : Image.network(
                    _currentStory.mediaUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const NoInternetPlaceholder(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                  ),
          ),
          if (_currentStory.caption != null && _currentStory.caption!.isNotEmpty)
            Positioned(
              left: (_currentStory.captionX ?? 0.5) * MediaQuery.of(context).size.width - 100,
              top: (_currentStory.captionY ?? 0.5) * MediaQuery.of(context).size.height - 20,
              width: 200,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.25),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _currentStory.caption!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _parseCaptionColor(_currentStory.captionColor),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          if (_currentStory.hasPoll)
            Positioned(
              left: (_currentStory.pollX ?? 0.5) * MediaQuery.of(context).size.width - 120,
              top: (_currentStory.pollY ?? 0.4) * MediaQuery.of(context).size.height - 60,
              child: StoryPollSticker(
                question: _currentStory.pollQuestion!,
                optionA: _currentStory.pollOptionA!,
                optionB: _currentStory.pollOptionB!,
                interactive: true,
                storyId: _currentStory.id,
                isOwner: isMine,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: isMine ? _buildOwnerBar() : _buildViewerBar(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnerBar() {
    return Row(
      children: [
        Icon(Icons.visibility_outlined, color: Colors.white.withOpacity(0.8), size: 18),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () async {
            _progressController.stop();
            await showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.black87,
              builder: (_) => StoryViewersSheet(storyId: _currentStory.id),
            );
            _progressController.forward();
          },
          child: Text('${_currentStory.viewCount} views',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }

  Future<void> _toggleStoryLike() async {
    final wasLiked = _liked;
    setState(() {
      _liked = !_liked;
      _likeCount += _liked ? 1 : -1;
    });
    try {
      await _storyService.toggleLike(_currentStory.id, wasLiked);
    } catch (e) {
      if (mounted) {
        setState(() {
          _liked = wasLiked;
          _likeCount += wasLiked ? 1 : -1;
        });
      }
    }
  }

  Widget _buildViewerBar() {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white54),
            ),
            child: TextField(
              controller: _replyController,
              focusNode: _replyFocusNode,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Reply to story...',
                hintStyle: TextStyle(color: Colors.white70),
                border: InputBorder.none,
                isDense: true,
              ),
              onSubmitted: (text) async {
                if (text.trim().isEmpty) return;
                await _storyService.addComment(_currentStory.id, text.trim());
                _replyController.clear();
                _replyFocusNode.unfocus();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reply sent'), duration: Duration(seconds: 1)),
                  );
                }
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                _liked ? Icons.favorite : Icons.favorite_border,
                color: _liked ? Colors.redAccent : Colors.white,
              ),
              onPressed: _toggleStoryLike,
            ),
            if (_likeCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('$_likeCount', style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
          ],
        ),
      ],
    );
  }
}
