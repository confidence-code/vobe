import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/status_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_ring_avatar.dart';
import '../profile_screen_router.dart';
import 'hashtag_feed_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _auth = AuthService();
  final _statusService = StatusService();
  final _controller = TextEditingController();
  List<Profile> _results = [];
  Map<String, UserStatus> _statuses = {};
  bool _loading = false;

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() => _results = []);
      return;
    }
    if (trimmed.startsWith('#')) {
      // Hashtag mode: no profile search needed, just show a link to that
      // tag's feed below (see build()).
      setState(() {
        _results = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    final results = await _auth.searchProfiles(trimmed);
    final statuses = await _statusService.getStatusesFor(results.map((p) => p.id).toList());
    if (mounted) setState(() {
      _results = results;
      _statuses = statuses;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(title: const Text('Search')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              onChanged: _search,
              decoration: const InputDecoration(
                hintText: 'Search users or #hashtags',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 16),
            if (_loading) const CircularProgressIndicator(color: AppColors.primaryPurple),
            if (_controller.text.trim().startsWith('#') && _controller.text.trim().length > 1)
              Builder(builder: (context) {
                final tag = _controller.text.trim().substring(1);
                return ListTile(
                  leading: const Icon(Icons.tag, color: AppColors.primaryPurple),
                  title: Text('#$tag'),
                  subtitle: const Text('View posts with this hashtag'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => HashtagFeedScreen(tag: tag)),
                  ),
                );
              }),
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (context, i) {
                  final p = _results[i];
                  return ListTile(
                    leading: StatusRingAvatar(
                      avatarUrl: p.avatarUrl,
                      displayName: p.displayName ?? p.username,
                      status: _statuses[p.id],
                      radius: 20,
                    ),
                    title: Text(p.displayName ?? p.username),
                    subtitle: Text('@${p.username}'),
                    onTap: () => openProfile(context, p.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
