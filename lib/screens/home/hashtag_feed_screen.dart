import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/post_service.dart';
import '../../widgets/post_card.dart';

/// Shows every post whose caption contains the given hashtag, newest first.
class HashtagFeedScreen extends StatefulWidget {
  final String tag;

  const HashtagFeedScreen({super.key, required this.tag});

  @override
  State<HashtagFeedScreen> createState() => _HashtagFeedScreenState();
}

class _HashtagFeedScreenState extends State<HashtagFeedScreen> {
  final _service = PostService();
  List<Post> _posts = [];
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
      final posts = await _service.fetchPostsByHashtag(widget.tag);
      if (mounted) setState(() {
        _posts = posts;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = 'Could not load posts: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('#${widget.tag}')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    ],
                  )
                : _posts.isEmpty
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(48),
                            child: Center(
                                child: Text('No posts yet with #${widget.tag}',
                                    textAlign: TextAlign.center)),
                          ),
                        ],
                      )
                    : ListView.builder(
                        itemCount: _posts.length,
                        itemBuilder: (context, i) => PostCard(
                          post: _posts[i],
                          onChanged: _load,
                        ),
                      ),
      ),
    );
  }
}
