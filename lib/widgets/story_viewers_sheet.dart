import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/story_service.dart';
import '../theme/app_theme.dart';
import '../screens/profile_screen_router.dart';

/// Shown to a story's author: everyone who viewed it, with a heart badge
/// next to anyone who also liked it.
class StoryViewersSheet extends StatefulWidget {
  final String storyId;
  const StoryViewersSheet({super.key, required this.storyId});

  @override
  State<StoryViewersSheet> createState() => _StoryViewersSheetState();
}

class _StoryViewersSheetState extends State<StoryViewersSheet> {
  final _service = StoryService();
  List<Profile> _viewers = [];
  Set<String> _likerIds = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final viewers = await _service.fetchViewers(widget.storyId);
    final likers = await _service.fetchLikers(widget.storyId);
    if (mounted) setState(() {
      _viewers = viewers;
      _likerIds = likers.map((p) => p.id).toSet();
      _loading = false;
    });
  }

  void _openProfile(Profile p) {
    Navigator.of(context).pop();
    openProfile(context, p.id);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(
            color: context.palette.tint, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 12),
          Text('${_viewers.length} ${_viewers.length == 1 ? 'view' : 'views'}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const Divider(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
                : _viewers.isEmpty
                    ? Center(child: Text('No views yet', style: TextStyle(color: context.palette.textMuted)))
                    : ListView.builder(
                        itemCount: _viewers.length,
                        itemBuilder: (context, i) {
                          final p = _viewers[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: context.palette.tint,
                              backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                              child: p.avatarUrl == null ? const Icon(Icons.person, color: AppColors.primaryPurple) : null,
                            ),
                            title: Text(p.displayName ?? p.username),
                            subtitle: Text('@${p.username}'),
                            trailing: _likerIds.contains(p.id)
                                ? const Icon(Icons.favorite, size: 18, color: Colors.redAccent)
                                : null,
                            onTap: () => _openProfile(p),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
