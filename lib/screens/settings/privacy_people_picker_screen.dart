import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

/// Searchable multi-select list of people, pre-populated with
/// [initiallySelected]. Pops with the final selected profile ids, or null
/// if the user backs out without saving.
class PrivacyPeoplePickerScreen extends StatefulWidget {
  final String title;
  final List<Profile> initiallySelected;

  const PrivacyPeoplePickerScreen({
    super.key,
    required this.title,
    required this.initiallySelected,
  });

  @override
  State<PrivacyPeoplePickerScreen> createState() => _PrivacyPeoplePickerScreenState();
}

class _PrivacyPeoplePickerScreenState extends State<PrivacyPeoplePickerScreen> {
  final _authService = AuthService();
  final _searchController = TextEditingController();
  List<Profile> _results = [];
  late final Map<String, Profile> _selected;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _selected = {for (final p in widget.initiallySelected) p.id: p};
  }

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_selected.keys.toList()),
            child: const Text('Save', style: TextStyle(color: AppColors.primaryPurple, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Column(
        children: [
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _searchController,
              onChanged: _search,
              decoration: const InputDecoration(
                hintText: 'Search people',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (_searching) const Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(color: AppColors.primaryPurple),
          ),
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
