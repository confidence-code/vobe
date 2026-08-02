import 'package:flutter/material.dart';
import '../services/status_service.dart';
import '../theme/app_theme.dart';

const _kVibeOptions = ['😊', '😴', '🎉', '💜', '🔥', '😢', '🧠', '☕', '🎧', '✈️'];

class SetStatusSheet extends StatefulWidget {
  const SetStatusSheet({super.key});

  @override
  State<SetStatusSheet> createState() => _SetStatusSheetState();
}

class _SetStatusSheetState extends State<SetStatusSheet> {
  final _service = StatusService();
  final _textCtrl = TextEditingController();
  String _selectedEmoji = _kVibeOptions.first;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    await _service.setStatus(
      emoji: _selectedEmoji,
      text: _textCtrl.text.trim().isEmpty ? null : _textCtrl.text.trim(),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Set your vibe', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 4),
          Text('Shows as a ring around your avatar for 24 hours.',
              style: TextStyle(color: context.palette.textMuted, fontSize: 12)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _kVibeOptions.map((emoji) {
              final selected = emoji == _selectedEmoji;
              return GestureDetector(
                onTap: () => setState(() => _selectedEmoji = emoji),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: selected ? context.palette.tint : Colors.transparent,
                    border: Border.all(color: selected ? AppColors.primaryPurple : context.palette.tint),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _textCtrl,
            maxLength: 40,
            decoration: const InputDecoration(hintText: 'Say more (optional)'),
          ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 18, width: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Set vibe'),
            ),
          ),
        ],
      ),
    );
  }
}
