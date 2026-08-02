import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/post_service.dart';
import '../../theme/app_theme.dart';
import '../post/post_detail_screen.dart';

/// Grid of posts the current user has saved/bookmarked — same 3-column
/// layout as the profile's own-posts grid.
class SavedPostsScreen extends StatefulWidget {
  const SavedPostsScreen({super.key});

  @override
  State<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends State<SavedPostsScreen> {
  final _service = PostService();
  List<Post> _posts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final posts = await _service.fetchSavedPosts();
    if (mounted) setState(() {
      _posts = posts;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(title: const Text('Saved')),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
            : _posts.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 120),
                      Center(
                        child: Column(
                          children: [
                            Icon(Icons.bookmark_border, size: 48, color: context.palette.textMuted),
                            const SizedBox(height: 12),
                            Text('No saved posts yet', style: TextStyle(color: context.palette.textMuted)),
                          ],
                        ),
                      ),
                    ],
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(8),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 4,
                    ),
                    itemCount: _posts.length,
                    itemBuilder: (context, i) {
                      final post = _posts[i];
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
      ),
    );
  }
}
