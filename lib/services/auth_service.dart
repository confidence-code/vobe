import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';

class AuthService {
  final SupabaseClient _client = Supabase.instance.client;
  final _uuid = const Uuid();

  User? get currentUser => _client.auth.currentUser;
  String? get currentUserId => _client.auth.currentUser?.id;
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<void> signUp({
    required String email,
    required String password,
    required String username,
    String? nickname,
    DateTime? birthday,
  }) async {
    await _client.auth.signUp(
      email: email,
      password: password,
      data: {
        'username': username,
        'display_name': nickname ?? username,
        if (nickname != null) 'nickname': nickname,
        if (birthday != null) 'birthday': birthday.toIso8601String().split('T').first,
      },
    );
  }

  /// Upload a profile photo (as raw bytes) to the 'avatars' bucket and return its public URL.
  /// Works on web, mobile, and desktop since it never touches dart:io.
  Future<String> uploadAvatar(Uint8List bytes, {String ext = 'jpg'}) async {
    final userId = currentUserId;
    final path = '$userId/${_uuid.v4()}.$ext';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
    return _client.storage.from('avatars').getPublicUrl(path);
  }

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  /// Permanently deletes the current user's account and all their data —
  /// calls the delete-account edge function (which uses admin privileges
  /// the client doesn't have) and then clears the local session. There is
  /// no undo once this succeeds.
  Future<void> deleteAccount() async {
    final response = await _client.functions.invoke('delete-account');
    final data = response.data;
    if (data is Map && data['error'] != null) {
      throw Exception(data['error']);
    }
    await _client.auth.signOut();
  }

  Future<Profile?> getProfile(String userId) async {
    final data = await _client.from('profiles').select().eq('id', userId).maybeSingle();
    if (data == null) return null;
    return Profile.fromMap(data);
  }

  Future<void> updateProfile({
    required String userId,
    String? displayName,
    String? nickname,
    DateTime? birthday,
    String? bio,
    String? avatarUrl,
  }) async {
    final updates = <String, dynamic>{};
    if (displayName != null) updates['display_name'] = displayName;
    if (nickname != null) updates['nickname'] = nickname;
    if (birthday != null) updates['birthday'] = birthday.toIso8601String().split('T').first;
    if (bio != null) updates['bio'] = bio;
    if (avatarUrl != null) updates['avatar_url'] = avatarUrl;
    if (updates.isEmpty) return;
    await _client.from('profiles').update(updates).eq('id', userId);
  }

  Future<List<Profile>> searchProfiles(String query) async {
    final data = await _client
        .from('profiles')
        .select()
        .ilike('username', '%$query%')
        .limit(20);
    return (data as List).map((e) => Profile.fromMap(e)).toList();
  }
}
