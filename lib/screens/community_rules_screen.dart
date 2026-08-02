import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A single rule row: a bold title plus its description, numbered.
class _RuleItem {
  final int number;
  final String title;
  final String body;
  const _RuleItem(this.number, this.title, this.body);
}

/// A section of rules under a shared heading (e.g. "Be Respectful").
class _RuleSection {
  final String heading;
  final List<_RuleItem> items;
  const _RuleSection(this.heading, this.items);
}

const List<_RuleSection> _sections = [
  _RuleSection('Be Respectful', [
    _RuleItem(1, 'No hate or bullying', 'No racism, tribalism, insults, threats'),
    _RuleItem(2, 'No spam', 'No posting the same thing 10 times or fake promos'),
    _RuleItem(3, 'Keep it real', 'No fake news, scams, or impersonating others'),
  ]),
  _RuleSection('Be Safe', [
    _RuleItem(4, 'No illegal stuff', 'No drugs, weapons, fraud, 18+ content'),
    _RuleItem(5, 'Protect privacy', "Don't share people's phone, address, bank details"),
    _RuleItem(6, 'Report problems', 'See something bad? Tap "Report" and we\'ll handle it'),
  ]),
];

/// Read-only "Community Rules" screen. Linked from the profile screen and
/// shown (optionally) during sign-up so people know what's expected before
/// they start posting.
class CommunityRulesScreen extends StatelessWidget {
  const CommunityRulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Community Rules')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryPurple, AppColors.accentPurple],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.shield_outlined, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "A few ground rules so Vobe stays good for everyone.",
                  style: TextStyle(color: palette.textMuted, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          for (final section in _sections) ...[
            Text(
              section.heading,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ...section.items.map((rule) => _RuleTile(rule: rule)),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _RuleTile extends StatelessWidget {
  final _RuleItem rule;
  const _RuleTile({required this.rule});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.tint.withOpacity(0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.primaryPurple,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${rule.number}',
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  rule.body,
                  style: TextStyle(fontSize: 13, color: palette.textMuted, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
