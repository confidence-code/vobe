import 'package:flutter/material.dart';

/// Shown in place of a network image when it fails to load — most commonly
/// because the device has no internet connection. Replaces Flutter's
/// default broken-image icon with a clearer message.
class NoInternetPlaceholder extends StatelessWidget {
  /// Background color behind the icon/text. Pass a dark color (e.g. black)
  /// for full-screen viewers, or leave null to use a subtle grey that works
  /// on light and dark themes.
  final Color? backgroundColor;
  final Color? foregroundColor;
  final bool compact;

  const NoInternetPlaceholder({
    super.key,
    this.backgroundColor,
    this.foregroundColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = foregroundColor ?? Colors.grey.shade600;
    return Container(
      color: backgroundColor ?? Colors.grey.shade300,
      alignment: Alignment.center,
      padding: EdgeInsets.all(compact ? 4 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.wifi_off_rounded, color: fg, size: compact ? 18 : 32),
          if (!compact) ...[
            const SizedBox(height: 6),
            Text(
              'No internet connection',
              textAlign: TextAlign.center,
              style: TextStyle(color: fg, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
