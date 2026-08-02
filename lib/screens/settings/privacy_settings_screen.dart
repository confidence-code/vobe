import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/privacy_service.dart';
import '../../theme/app_theme.dart';
import '../auth/login_screen.dart';
import 'privacy_people_picker_screen.dart';

/// Global "Who can see my posts / stories" settings, WhatsApp Status-style:
/// Everyone, My followers, Everyone except..., or Only share with... —
/// plus a "Danger zone" at the bottom for permanently deleting the account.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  final _privacyService = PrivacyService();
  final _authService = AuthService();

  VisibilityMode? _postMode;
  VisibilityMode? _storyMode;
  bool _loading = true;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _privacyService.getPostVisibility(),
      _privacyService.getStoryVisibility(),
    ]);
    if (!mounted) return;
    setState(() {
      _postMode = results[0];
      _storyMode = results[1];
      _loading = false;
    });
  }

  Future<void> _setMode(String contentType, VisibilityMode mode) async {
    setState(() {
      if (contentType == 'post') {
        _postMode = mode;
      } else {
        _storyMode = mode;
      }
    });
    if (contentType == 'post') {
      await _privacyService.setPostVisibility(mode);
    } else {
      await _privacyService.setStoryVisibility(mode);
    }
    // 'except'/'only' need a people list — take them straight there.
    if (mode == VisibilityMode.except || mode == VisibilityMode.only) {
      if (mounted) await _editList(contentType);
    }
  }

  Future<void> _editList(String contentType) async {
    final current = await _privacyService.getExceptions(contentType);
    if (!mounted) return;
    final mode = contentType == 'post' ? _postMode : _storyMode;
    final title = mode == VisibilityMode.only ? 'Only share with' : 'Hide from';
    final result = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => PrivacyPeoplePickerScreen(title: title, initiallySelected: current),
      ),
    );
    if (result != null) {
      await _privacyService.setExceptions(contentType, result);
    }
  }

  Widget _buildSection(String title, String contentType, VisibilityMode? current) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text(title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryPurple)),
        ),
        ...VisibilityMode.values.map((mode) {
          final selected = current == mode;
          return ListTile(
            leading: Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppColors.primaryPurple : null,
            ),
            title: Text(mode.label),
            subtitle: Text(mode.description),
            trailing: (selected && (mode == VisibilityMode.except || mode == VisibilityMode.only))
                ? TextButton(
                    onPressed: () => _editList(contentType),
                    child: const Text('Edit list'),
                  )
                : null,
            onTap: () => _setMode(contentType, mode),
          );
        }),
      ],
    );
  }

  /// Two-step confirmation: an explanatory dialog, then requiring the user
  /// to type DELETE to actually enable the destructive action — makes it
  /// hard to trigger by accident while still being a single flow.
  Future<void> _confirmDeleteAccount() async {
    final confirmTextController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final canConfirm = confirmTextController.text.trim().toUpperCase() == 'DELETE';
          return AlertDialog(
            title: const Text('Delete your account?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This permanently deletes your profile, posts, stories, messages, and all other '
                  'data. This cannot be undone.',
                ),
                const SizedBox(height: 16),
                Text('Type DELETE to confirm:',
                    style: TextStyle(fontWeight: FontWeight.bold, color: context.palette.textMuted)),
                const SizedBox(height: 8),
                TextField(
                  controller: confirmTextController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(hintText: 'DELETE'),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: canConfirm ? () => Navigator.of(dialogContext).pop(true) : null,
                child: const Text('Delete forever', style: TextStyle(color: Colors.red)),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await _authService.deleteAccount();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _deleting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete account: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryPurple))
          : ListView(
              children: [
                _buildSection('Who can see my posts', 'post', _postMode),
                const Divider(height: 32),
                _buildSection('Who can see my stories', 'story', _storyMode),
                const Divider(height: 32),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text('Danger zone',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.red)),
                ),
                ListTile(
                  leading: _deleting
                      ? const SizedBox(
                          width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.red))
                      : const Icon(Icons.delete_forever, color: Colors.red),
                  title: const Text('Delete account', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Permanently deletes your account and all your data'),
                  onTap: _deleting ? null : _confirmDeleteAccount,
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
