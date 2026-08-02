import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class StatusRingAvatar extends StatelessWidget {
  final String? avatarUrl;
  final double radius;
  final UserStatus? status;
  final String displayName;
  final bool isOnline;
  /// If provided, this replaces the default tap behavior (viewing the
  /// status) entirely — used on the profile screen so tapping the big
  /// profile picture opens the full-screen zoomable photo viewer instead.
  final VoidCallback? onTap;

  const StatusRingAvatar({
    super.key,
    required this.avatarUrl,
    required this.displayName,
    this.radius = 20,
    this.status,
    this.isOnline = false,
    this.onTap,
  });

  void _showStatus(BuildContext context) {
    if (status == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(status!.emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text('$displayName\'s vibe', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            if (status!.text != null && status!.text!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(status!.text!, style: TextStyle(color: context.palette.textMuted)),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasStatus = status != null;
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: context.palette.tint,
      backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
      child: avatarUrl == null ? Icon(Icons.person, color: AppColors.primaryPurple, size: radius) : null,
    );

    return GestureDetector(
      onTap: onTap ?? (hasStatus ? () => _showStatus(context) : null),
      child: Container(
        padding: EdgeInsets.all(hasStatus ? 2.2 : 0),
        decoration: hasStatus
            ? const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [AppColors.accentPurple, AppColors.primaryPurple, Color(0xFFFF9DE8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              )
            : null,
        child: Container(
          padding: EdgeInsets.all(hasStatus ? 2 : 0),
          decoration: hasStatus ? BoxDecoration(shape: BoxShape.circle, color: context.palette.card) : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              if (hasStatus)
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(color: context.palette.card, shape: BoxShape.circle),
                    child: Text(status!.emoji, style: const TextStyle(fontSize: 12)),
                  ),
                ),
              if (isOnline)
                Positioned(
                  top: -1,
                  right: -1,
                  child: Container(
                    width: radius * 0.42,
                    height: radius * 0.42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3DD16A),
                      shape: BoxShape.circle,
                      border: Border.all(color: context.palette.card, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
