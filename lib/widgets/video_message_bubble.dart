import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import '../theme/app_theme.dart';
import 'no_internet_placeholder.dart';

/// A video attached to a chat message. Shows a bounded inline player with
/// standard controls (via chewie) — tap play to start, same as a video in
/// the feed.
class VideoMessageBubble extends StatefulWidget {
  final String url;
  final bool isMe;
  final bool uploading;

  const VideoMessageBubble({
    super.key,
    required this.url,
    required this.isMe,
    this.uploading = false,
  });

  @override
  State<VideoMessageBubble> createState() => _VideoMessageBubbleState();
}

class _VideoMessageBubbleState extends State<VideoMessageBubble> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _failed = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (!widget.uploading) _init();
  }

  @override
  void didUpdateWidget(covariant VideoMessageBubble old) {
    super.didUpdateWidget(old);
    // Once the upload finishes and the real URL is in place, load the player.
    if (old.uploading && !widget.uploading && _videoController == null) {
      _init();
    }
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() {
        _videoController = controller;
        _chewieController = ChewieController(
          videoPlayerController: controller,
          autoPlay: false,
          looping: false,
          aspectRatio: controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
          materialProgressColors: ChewieProgressColors(
            playedColor: AppColors.primaryPurple,
            handleColor: AppColors.primaryPurple,
          ),
        );
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      width: 240,
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.black,
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.uploading
          ? const SizedBox(
              height: 135,
              child: Center(child: CircularProgressIndicator(color: Colors.white)),
            )
          : _failed
              ? const SizedBox(
                  height: 135,
                  child: NoInternetPlaceholder(backgroundColor: Colors.black, foregroundColor: Colors.white),
                )
              : _ready && _chewieController != null
                  ? AspectRatio(
                      aspectRatio: _chewieController!.aspectRatio ?? 16 / 9,
                      child: Chewie(controller: _chewieController!),
                    )
                  : const SizedBox(
                      height: 135,
                      child: Center(child: CircularProgressIndicator(color: AppColors.primaryPurple)),
                    ),
    );
  }
}
