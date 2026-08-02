import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/group_service.dart';
import '../../theme/app_theme.dart';
import 'group_chat_screen.dart';

/// Lets the user search for people, multi-select them, name the group,
/// and create it — then jumps straight into the new group chat.
class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _authService = AuthService();
  final _groupService = GroupService();
  final _searchController = TextEditingController();
  final _nameController = TextEditingController();

  List<Profile> _results = [];
  final Map<String, Profile> _selected = {};
  bool _searching = false;
  bool _creating = false;

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    final results = await _authService.searchProfiles(query.trim());
    if (mounted) {
      setState(() {
        _results = results.where((p) => p.id != _authService.currentUserId).toList();
        _searching = false;
      });
    }
  }

  void _toggle(Profile p) {
    setState(() {
      if (_selected.containsKey(p.id)) {
        _selected.remove(p.id);
      } else {
        _selected[p.id] = p;
      }
    });
  }

  Future<void> _createGroup() async {
    if (_selected.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick at least 2 people for a group')),
      );
      return;
    }
    var name = _nameController.text.trim();
    if (name.isEmpty) {
      name = _selected.values.map((p) => p.displayName ?? p.username).take(3).join(', ');
    }
    setState(() => _creating = true);
    try {
      final group = await _groupService.createGroup(
        name: name,
        memberIds: _selected.keys.toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => GroupChatScreen(group: group)),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _creating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create group: $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: const Text('New Group'),
        actions: [
          TextButton(
            onPressed: _creating ? null : _createGroup,
            child: _creating
                ? const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryPurple))
                : const Text('Create', style: TextStyle(color: AppColors.primaryPurple, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                hintText: 'Group name (optional)',
                prefixIcon: Icon(Icons.groups_outlined),
              ),
            ),
          ),
          if (_selected.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: _selected.values.map((p) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Chip(
                      avatar: CircleAvatar(
                        backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                        backgroundColor: context.palette.tint,
                        child: p.avatarUrl == null ? const Icon(Icons.person, size: 14) : null,
                      ),
                      label: Text(p.displayName ?? p.username),
                      onDeleted: () => _toggle(p),
                    ),
                  );
                }).toList(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchController,
              onChanged: _search,
              decoration: const InputDecoration(
                hintText: 'Search users to add',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_searching) const CircularProgressIndicator(color: AppColors.primaryPurple),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, i) {
                final p = _results[i];
                final isSelected = _selected.containsKey(p.id);
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                    backgroundColor: context.palette.tint,
                    child: p.avatarUrl == null ? const Icon(Icons.person, color: AppColors.primaryPurple) : null,
                  ),
                  title: Text(p.displayName ?? p.username),
                  subtitle: Text('@${p.username}'),
                  trailing: Icon(
                    isSelected ? Icons.check_circle : Icons.circle_outlined,
                    color: isSelected ? AppColors.primaryPurple : context.palette.textMuted,
                  ),
                  onTap: () => _toggle(p),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
