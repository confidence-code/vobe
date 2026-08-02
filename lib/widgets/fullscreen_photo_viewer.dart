import 'package:flutter/material.dart';

/// A simple black-background, pinch-to-zoom fullscreen viewer for a single
/// network image (e.g. tapping a profile avatar). Tap anywhere outside the
/// image, or the close button, to dismiss.
class FullscreenPhotoViewer extends StatelessWidget {
  final String imageUrl;
  final String? heroTag;

  const FullscreenPhotoViewer({super.key, required this.imageUrl, this.heroTag});

  static Route<void> route(String imageUrl, {String? heroTag}) {
    return PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (_, __, ___) => FullscreenPhotoViewer(imageUrl: imageUrl, heroTag: heroTag),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.network(
      imageUrl,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Center(
        child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 64),
      ),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const Center(
          child: CircularProgressIndicator(color: Colors.white70),
        );
      },
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: heroTag != null ? Hero(tag: heroTag!, child: image) : image,
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
