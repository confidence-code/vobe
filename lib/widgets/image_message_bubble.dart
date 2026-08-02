import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../theme/app_theme.dart';
import 'no_internet_placeholder.dart';
import 'photo_viewer_screen.dart';

/// A photo attached to a chat message — a rounded thumbnail that opens
/// full-screen (with pinch-to-zoom) when tapped, same as feed post photos.
class ImageMessageBubble extends StatelessWidget {
  final String url;
  final bool isMe;
  final bool uploading;

  const ImageMessageBubble({
    super.key,
    required this.url,
    required this.isMe,
    this.uploading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      constraints: const BoxConstraints(maxWidth: 220, maxHeight: 260),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: GestureDetector(
          onTap: uploading
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => PhotoViewerScreen(imageUrl: url)),
                  ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: 220,
                height: 220,
                placeholder: (_, __) => Container(
                  color: context.palette.tint,
                  width: 220,
                  height: 220,
                  alignment: Alignment.center,
                  child: const CircularProgressIndicator(color: AppColors.primaryPurple),
                ),
                errorWidget: (_, __, ___) => const SizedBox(
                  width: 220,
                  height: 220,
                  child: NoInternetPlaceholder(),
                ),
              ),
              if (uploading)
                Container(
                  width: 220,
                  height: 220,
                  color: Colors.black.withOpacity(0.35),
                  alignment: Alignment.center,
                  child: const CircularProgressIndicator(color: Colors.white),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
