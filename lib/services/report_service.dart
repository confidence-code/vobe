import 'package:supabase_flutter/supabase_flutter.dart';

/// Standard set of reasons shown in the report sheet — keep these in sync
/// with the numbered Community Rules so a report reason maps cleanly to
/// the rule it broke.
const List<String> kReportReasons = [
  'Hate speech or bullying',
  'Spam or fake promotion',
  'Fake news, scam, or impersonation',
  'Illegal content',
  'Privacy violation',
  'Something else',
];

/// Handles two write-only "tell us about it" flows:
/// - reporting another user (optionally about a specific post) for
///   breaking the Community Rules
/// - general app feedback/complaints, unrelated to any other user
///
/// Both just insert a row for later human review in Supabase — there's no
/// read-back or in-app moderation UI (yet).
class ReportService {
  final SupabaseClient _client = Supabase.instance.client;

  Future<void> reportUser({
    required String reportedUserId,
    required String reason,
    String? details,
    String? postId,
  }) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) throw Exception('You need to be signed in to report something.');
    if (me == reportedUserId) throw Exception("You can't report yourself.");

    await _client.from('user_reports').insert({
      'reporter_id': me,
      'reported_user_id': reportedUserId,
      'post_id': postId,
      'reason': reason,
      'details': (details != null && details.trim().isNotEmpty) ? details.trim() : null,
    });
  }

  Future<void> submitFeedback(String message) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) throw Exception('You need to be signed in to send feedback.');
    final trimmed = message.trim();
    if (trimmed.isEmpty) throw Exception('Feedback message is empty.');

    await _client.from('app_feedback').insert({
      'user_id': me,
      'message': trimmed,
    });
  }
}
