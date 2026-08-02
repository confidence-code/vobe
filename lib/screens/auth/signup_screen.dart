import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import '../community_rules_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _auth = AuthService();
  final _picker = ImagePicker();

  final _usernameCtrl = TextEditingController();
  final _nicknameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  Uint8List? _avatarBytes;
  String _avatarExt = 'jpg';
  DateTime? _birthday;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;

  Future<void> _pickAvatar() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        _avatarBytes = bytes;
        _avatarExt = picked.name.contains('.') ? picked.name.split('.').last : 'jpg';
      });
    }
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: AppColors.primaryPurple),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _birthday = picked);
  }

  Future<void> _signup() async {
    if (_usernameCtrl.text.trim().isEmpty || _emailCtrl.text.trim().isEmpty || _passCtrl.text.isEmpty) {
      setState(() => _error = 'Username, email, and password are required.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _auth.signUp(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        username: _usernameCtrl.text.trim(),
        nickname: _nicknameCtrl.text.trim().isEmpty ? null : _nicknameCtrl.text.trim(),
        birthday: _birthday,
      );

      // If Supabase has "Confirm email" enabled, there's no active session
      // yet — the user has to click the link in their inbox first. Don't
      // try to navigate into the signed-in app in that case.
      if (_auth.currentUserId == null) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = null;
        });
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Check your email'),
            content: const Text(
                'We sent you a confirmation link. Please verify your email, then log in.'),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pop(); // back to login screen
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }

      // Upload avatar now that we have a signed-in user id.
      if (_avatarBytes != null) {
        final url = await _auth.uploadAvatar(_avatarBytes!, ext: _avatarExt);
        await _auth.updateProfile(userId: _auth.currentUserId!, avatarUrl: url);
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    } catch (e) {
      setState(() => _error = 'Could not sign up. Try a different email or username.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              const Text('Join Vobe',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.primaryPurple)),
              const SizedBox(height: 24),

              // Avatar picker
              Center(
                child: GestureDetector(
                  onTap: _pickAvatar,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: context.palette.tint,
                        backgroundImage: _avatarBytes != null ? MemoryImage(_avatarBytes!) : null,
                        child: _avatarBytes == null
                            ? const Icon(Icons.person, size: 44, color: AppColors.primaryPurple)
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: AppColors.primaryPurple,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text('Add a profile photo', style: TextStyle(color: context.palette.textMuted, fontSize: 12)),
              ),
              const SizedBox(height: 24),

              TextField(
                controller: _usernameCtrl,
                decoration: const InputDecoration(hintText: 'Username', prefixIcon: Icon(Icons.person_outline)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nicknameCtrl,
                decoration: const InputDecoration(hintText: 'Nickname (optional)', prefixIcon: Icon(Icons.badge_outlined)),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _pickBirthday,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.cake_outlined)),
                  child: Text(
                    _birthday == null ? 'Birthday (optional)' : DateFormat.yMMMd().format(_birthday!),
                    style: TextStyle(color: _birthday == null ? context.palette.textMuted : context.palette.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passCtrl,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  hintText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility,
                        color: context.palette.textMuted),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _loading ? null : _signup,
                  child: _loading
                      ? const SizedBox(
                          height: 20, width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Sign Up'),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CommunityRulesScreen()),
                  ),
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 12.5, color: context.palette.textMuted),
                      children: const [
                        TextSpan(text: 'By signing up, you agree to our '),
                        TextSpan(
                          text: 'Community Rules',
                          style: TextStyle(color: AppColors.primaryPurple, fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
