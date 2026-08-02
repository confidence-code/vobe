import 'package:flutter/material.dart';
import '../services/report_service.dart';
import '../theme/app_theme.dart';

/// Bottom sheet for reporting a user (optionally about one specific post)
/// for breaking the Community Rules. Self-contained: picks a reason,
/// takes optional details, submits, and pops itself with `true` on
/// success so the caller can show a confirmation.
class ReportUserSheet extends StatefulWidget {
  final String reportedUserId;
  final String? postId;

  const ReportUserSheet({super.key, required this.reportedUserId, this.postId});

  @override
  State<ReportUserSheet> createState() => _ReportUserSheetState();
}

class _ReportUserSheetState extends State<ReportUserSheet> {
  final _service = ReportService();
  final _detailsCtrl = TextEditingController();
  String? _reason;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason == null) {
      setState(() => _error = 'Pick a reason first.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await _service.reportUser(
        reportedUserId: widget.reportedUserId,
        reason: _reason!,
        details: _detailsCtrl.text,
        postId: widget.postId,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = "Couldn't send report: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report this ${widget.postId != null ? 'post' : 'user'}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 4),
            Text('This is sent privately for review — the user won\'t be notified.',
                style: TextStyle(color: palette.textMuted, fontSize: 12.5)),
            const SizedBox(height: 12),
            ...kReportReasons.map(
              (reason) => RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: AppColors.primaryPurple,
                title: Text(reason, style: const TextStyle(fontSize: 14)),
                value: reason,
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _detailsCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Add details (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600),
                child: _submitting
                    ? const SizedBox(
                        height: 18, width: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Submit Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
