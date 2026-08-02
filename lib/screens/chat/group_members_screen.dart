import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/group_service.dart';
import '../../theme/app_theme.dart';
import '../profile_screen_router.dart';

/// WhatsApp-style group members list: shows who's in the group with an
/// "Admin" badge, and — for admins only — lets you add people, remove
/// members, and promote/demote other admins.
class GroupMembersScreen extends StatefulWidget {
  final GroupChat group;

  const GroupMembersScreen({super.key, required this.group});

  @override
  State<GroupMembersScreen> createState() => _GroupMembersScreenState();
}

class _GroupMembersScreenState extends State<GroupMembersScreen> {
  final _groupService = GroupService();
  final _authService = AuthService();

  late GroupChat _group;
  bool _loading = false;

  bool get _iAmAdmin => _group.adminIds.contains(_authService.currentUserId);

  @override
  void initState() {
    super.initState();
    _group = widget.group;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final fresh = await _groupService.fetchGroup(widget.group.id);
    if (mounted) setState(() {
      _group = fresh;
      _loading = false;
    });
  }

  Future<void> _addMembers() async {
    final myId = _authService.currentUserId;
    final existingIds = _group.members.map((m) => m.id).toSet();
    final searchController = TextEditingController();
    List<Profile> results = [];
    final selected = <String, Profile>{};

    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return StatefulBuilder(builder: (sheetContext, setSheetState) {
          Future<void> search(String query) async {
            if (query.trim().isEmpty) {
              setSheetState(() => results = []);
              return;
            }
            final found = await _authService.searchProfiles(query.trim());
            setSheetState(() {
              results = found.where((p) => p.id != myId && !existingIds.contains(p.id)).toList();
            });
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16, right: 16, top: 16,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
            ),
            child: SizedBox(
              height: 420,
              child: Column(
                children: [
                  Row(
                    children: [
                      const Text('Add members', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const Spacer(),
                      TextButton(
                        onPressed: selected.isEmpty
                            ? null
                            : () async {
                                for (final p in selected.values) {
                                  await _groupService.addMember(_group.id, p.id);
                                }
                                Navigator.of(sheetContext).pop(true);
                              },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: searchController,
                    onChanged: search,
                    decoration: const InputDecoration(hintText: 'Search people', prefixIcon: Icon(Icons.search)),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, i) {
                        final p = results[i];
                        final isSelected = selected.containsKey(p.id);
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                            backgroundColor: context.palette.tint,
                            child: p.avatarUrl == null ? const Icon(Icons.person) : null,
                          ),
                          title: Text(p.displayName ?? p.username),
                          subtitle: Text('@${p.username}'),
                          trailing: Icon(isSelected ? Icons.check_circle : Icons.circle_outlined,
                              color: isSelected ? AppColors.primaryPurple : null),
                          onTap: () => setSheetState(() {
                            if (isSelected) {
                              selected.remove(p.id);
                            } else {
                              selected[p.id] = p;
                            }
                          }),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );

    if (added == true) _refresh();
  }

  Future<void> _showMemberActions(Profile member) async {
    final myId = _authService.currentUserId;
    final isSelf = member.id == myId;
    final isTargetAdmin = _group.adminIds.contains(member.id);
    final isCreator = member.id == _group.createdBy;

    if (!_iAmAdmin || isSelf) return; // only admins act on OTHER members here

    final action = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(isTargetAdmin ? Icons.remove_moderator_outlined : Icons.admin_panel_settings_outlined),
              title: Text(isTargetAdmin ? 'Dismiss as admin' : 'Make group admin'),
              onTap: () => Navigator.of(sheetContext).pop('toggle_admin'),
            ),
            if (!isCreator)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined, color: Colors.red),
                title: const Text('Remove from group', style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.of(sheetContext).pop('remove'),
              ),
          ],
        ),
      ),
    );

    if (action == 'toggle_admin') {
      await _groupService.setAdmin(_group.id, member.id, !isTargetAdmin);
      _refresh();
    } else if (action == 'remove') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Remove ${member.displayName ?? member.username}?'),
          content: const Text('They will no longer be able to see this group\'s messages.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await _groupService.removeMember(_group.id, member.id);
        _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(title: Text('${_group.members.length} members')),
      body: RefreshIndicator(
        color: AppColors.primaryPurple,
        onRefresh: _refresh,
        child: ListView(
          children: [
            if (_iAmAdmin)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.primaryPurple,
                  child: Icon(Icons.person_add, color: Colors.white),
                ),
                title: const Text('Add members', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: _addMembers,
              ),
            if (_loading) const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(color: AppColors.primaryPurple)),
            ),
            ..._group.members.map((p) {
              final isAdmin = _group.adminIds.contains(p.id);
              return ListTile(
                leading: CircleAvatar(
                  backgroundImage: p.avatarUrl != null ? NetworkImage(p.avatarUrl!) : null,
                  backgroundColor: context.palette.tint,
                  child: p.avatarUrl == null ? const Icon(Icons.person, color: AppColors.primaryPurple) : null,
                ),
                title: Text(p.displayName ?? p.username),
                subtitle: Text(isAdmin ? 'Admin' : '@${p.username}',
                    style: isAdmin ? const TextStyle(color: AppColors.primaryPurple, fontWeight: FontWeight.w600) : null),
                onTap: () => openProfile(context, p.id),
                trailing: (_iAmAdmin && p.id != _authService.currentUserId)
                    ? IconButton(
                        icon: const Icon(Icons.more_vert),
                        onPressed: () => _showMemberActions(p),
                      )
                    : null,
              );
            }),
          ],
        ),
      ),
    );
  }
}
