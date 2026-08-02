import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import '../screens/story/story_text_editor_screen.dart';
import '../theme/app_theme.dart';

/// Matches WhatsApp's status video length cap.
const Duration kMaxStoryVideoDuration = Duration(seconds: 30);

/// Reads a video file's real duration and returns whether it's within
/// [kMaxStoryVideoDuration]. Shows an error snackbar and returns false if
/// it's too long or can't be checked.
///
/// On web, a picked file's path is a blob: URL with no real filesystem
/// behind it — VideoPlayerController.file() (dart:io based) isn't
/// supported there, so we use networkUrl() instead, which blob: URLs work
/// with directly.
Future<bool> _isWithinStoryDurationLimit(BuildContext context, String path) async {
  final controller = kIsWeb
      ? VideoPlayerController.networkUrl(Uri.parse(path))
      : VideoPlayerController.file(File(path));
  try {
    await controller.initialize();
    final duration = controller.value.duration;
    if (duration > kMaxStoryVideoDuration) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Story videos can be at most ${kMaxStoryVideoDuration.inSeconds}s long. '
              'This one is ${duration.inSeconds}s.')),
        );
      }
      return false;
    }
    return true;
  } catch (_) {
    return true;
  } finally {
    await controller.dispose();
  }
}

/// Shows a quick "Photo / Video" picker, then opens the text-editor preview
/// (where the user can add a draggable caption, like WhatsApp Status)
/// before posting. Returns true if a story was successfully added.
Future<bool> showAddStorySheet(BuildContext context) async {
  final picker = ImagePicker();

  Future<bool> openEditor(XFile? picked, bool isVideo) async {
    if (picked == null || !context.mounted) return false;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StoryTextEditorScreen(pickedFile: picked, isVideo: isVideo),
        fullscreenDialog: true,
      ),
    );
    return result ?? false;
  }

  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Add to your story', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.image_outlined, color: AppColors.primaryPurple),
              title: const Text('Photo'),
              onTap: () => Navigator.of(context).pop('photo'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined, color: AppColors.primaryPurple),
              title: const Text('Video'),
              onTap: () => Navigator.of(context).pop('video'),
            ),
          ],
        ),
      ),
    ),
  );

  if (choice == 'photo') {
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    return openEditor(picked, false);
  } else if (choice == 'video') {
    final picked = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: kMaxStoryVideoDuration,
    );
    if (picked == null) return false;
    if (!await _isWithinStoryDurationLimit(context, picked.path)) return false;
    return openEditor(picked, true);
  }
  return false;
}
