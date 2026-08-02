import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../screens/home/hashtag_feed_screen.dart';

/// Matches #word style hashtags. Letters, numbers, and underscores only —
/// stops at spaces, punctuation, and emoji.
final RegExp hashtagPattern = RegExp(r'#(\w+)');

/// Pulls every distinct hashtag (without the '#') out of [text], in the
/// order they first appear. Used when saving a post so tags could later be
/// indexed/searched server-side if needed.
List<String> extractHashtags(String? text) {
  if (text == null || text.isEmpty) return [];
  final seen = <String>{};
  for (final match in hashtagPattern.allMatches(text)) {
    seen.add(match.group(1)!.toLowerCase());
  }
  return seen.toList();
}

/// Renders [text] as a RichText/Text.rich with every #hashtag highlighted
/// and tappable — tapping one opens [HashtagFeedScreen] for that tag.
class HashtagText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const HashtagText(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final tagStyle = baseStyle.copyWith(
      color: AppColors.primaryPurple,
      fontWeight: FontWeight.w600,
    );

    final spans = <InlineSpan>[];
    var lastEnd = 0;

    for (final match in hashtagPattern.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start), style: baseStyle));
      }
      final tag = match.group(1)!;
      spans.add(TextSpan(
        text: '#$tag',
        style: tagStyle,
        recognizer: TapGestureRecognizer()
          ..onTap = () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => HashtagFeedScreen(tag: tag)),
              ),
      ));
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: baseStyle));
    }

    return Text.rich(TextSpan(children: spans));
  }
}
