import 'package:flutter/material.dart';
import '../services/story_service.dart';
import '../theme/app_theme.dart';

/// A poll sticker shown on a story: a question with two tappable options.
///
/// In [interactive] mode (the real story viewer), tapping an option casts
/// a vote and switches to a live results view with percentage bars. The
/// story owner always sees results (can't vote on their own poll).
///
/// In non-interactive mode (the story creation editor), it's just a
/// static preview of how the poll will look — no voting, no network calls.
class StoryPollSticker extends StatefulWidget {
  final String question;
  final String optionA;
  final String optionB;
  final bool interactive;
  final String? storyId;
  final bool isOwner;

  const StoryPollSticker({
    super.key,
    required this.question,
    required this.optionA,
    required this.optionB,
    this.interactive = false,
    this.storyId,
    this.isOwner = false,
  });

  @override
  State<StoryPollSticker> createState() => _StoryPollStickerState();
}

class _StoryPollStickerState extends State<StoryPollSticker> {
  final _storyService = StoryService();
  String? _myVote;
  Map<String, int>? _results;
  bool _loading = false;
  bool _voting = false;

  @override
  void initState() {
    super.initState();
    if (widget.interactive && widget.storyId != null) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final storyId = widget.storyId!;
    if (!widget.isOwner) {
      _myVote = await _storyService.getMyVote(storyId);
    }
    if (widget.isOwner || _myVote != null) {
      _results = await _storyService.getPollResults(storyId);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _vote(String option) async {
    if (_voting || widget.storyId == null) return;
    setState(() => _voting = true);
    await _storyService.voteOnPoll(widget.storyId!, option);
    _myVote = option;
    _results = await _storyService.getPollResults(widget.storyId!);
    if (mounted) setState(() => _voting = false);
  }

  bool get _showResults => widget.isOwner || _myVote != null;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.question,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
          else if (_showResults)
            _buildResults()
          else
            _buildVoteButtons(),
        ],
      ),
    );
  }

  Widget _buildVoteButtons() {
    return Column(
      children: [
        _voteButton(widget.optionA, 'a'),
        const SizedBox(height: 8),
        _voteButton(widget.optionB, 'b'),
      ],
    );
  }

  Widget _voteButton(String label, String option) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: widget.interactive && !_voting ? () => _vote(option) : null,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.primaryPurple),
          padding: const EdgeInsets.symmetric(vertical: 10),
        ),
        child: Text(label, style: const TextStyle(color: AppColors.primaryPurple, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _buildResults() {
    final a = _results?['a'] ?? 0;
    final b = _results?['b'] ?? 0;
    final total = a + b;
    final pctA = total == 0 ? 0.0 : a / total;
    final pctB = total == 0 ? 0.0 : b / total;

    return Column(
      children: [
        _resultBar(widget.optionA, pctA, _myVote == 'a'),
        const SizedBox(height: 8),
        _resultBar(widget.optionB, pctB, _myVote == 'b'),
        if (total > 0) ...[
          const SizedBox(height: 6),
          Text('$total vote${total == 1 ? '' : 's'}',
              style: TextStyle(color: Colors.black.withOpacity(0.5), fontSize: 11)),
        ],
      ],
    );
  }

  Widget _resultBar(String label, double pct, bool isMyVote) {
    return Stack(
      children: [
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.primaryPurple.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        FractionallySizedBox(
          widthFactor: pct.clamp(0.0, 1.0),
          child: Container(
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.primaryPurple.withOpacity(0.35),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                if (isMyVote) const Icon(Icons.check_circle, size: 14, color: AppColors.primaryPurple),
                if (isMyVote) const SizedBox(width: 4),
                Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                Text('${(pct * 100).round()}%',
                    style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
