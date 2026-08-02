import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';
import '../../services/post_service.dart';
import '../../theme/app_theme.dart';

/// Hard cap on how long a video post can be. Enforced both as a hint to
/// the OS picker (helps when recording fresh via camera) and as a real
/// check against the picked file's actual duration (since gallery picks
/// of existing videos aren't reliably trimmed by the OS picker alone).
const Duration kMaxPostVideoDuration = Duration(seconds: 60);

class CreatePostScreen extends StatefulWidget {
  /// If this screen was opened because another app shared a photo/video
  /// into Vobe, this is the local file path of that shared media.
  final String? sharedFilePath;
  final bool sharedIsVideo;
  /// Called when the user cancels out of the post — lets the parent (the
  /// bottom-nav tab host) switch back to the Feed tab, since this screen
  /// isn't pushed on the Navigator stack and has no back button of its own.
  final VoidCallback? onCancel;

  const CreatePostScreen({super.key, this.sharedFilePath, this.sharedIsVideo = false, this.onCancel});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _service = PostService();
  final _captionCtrl = TextEditingController();
  final _picker = ImagePicker();

  Uint8List? _mediaBytes;
  String _mediaExt = 'jpg';
  bool _isVideo = false;

  Uint8List? _musicBytes;
  String _musicExt = 'mp3';
  String? _musicName;

  // Text placed directly on the photo/video — like the story editor.
  String? _textOverlay;
  Color _overlayColor = Colors.white;
  Offset _overlayPosition = const Offset(0.5, 0.85);

  bool _posting = false;

  @override
  void initState() {
    super.initState();
    if (widget.sharedFilePath != null) {
      _loadSharedFile(widget.sharedFilePath!, widget.sharedIsVideo);
    }
  }

  /// Reads a video file's real duration via video_player and returns
  /// whether it's within [kMaxPostVideoDuration]. Shows an error snackbar
  /// and returns false if it's too long or can't be checked.
  Future<bool> _isWithinDurationLimit(String path) async {
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
      final duration = controller.value.duration;
      if (duration > kMaxPostVideoDuration) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Videos can be at most ${kMaxPostVideoDuration.inSeconds}s long. '
                'This one is ${duration.inSeconds}s.')),
          );
        }
        return false;
      }
      return true;
    } catch (_) {
      // Couldn't read duration — err on the side of allowing it rather
      // than blocking a valid post over a probing failure.
      return true;
    } finally {
      await controller.dispose();
    }
  }

  Future<void> _loadSharedFile(String path, bool isVideo) async {
    if (isVideo && !await _isWithinDurationLimit(path)) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    setState(() {
      _mediaBytes = bytes;
      _mediaExt = path.contains('.') ? path.split('.').last : (isVideo ? 'mp4' : 'jpg');
      _isVideo = isVideo;
    });
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        _mediaBytes = bytes;
        _mediaExt = picked.name.contains('.') ? picked.name.split('.').last : 'jpg';
        _isVideo = false;
      });
    }
  }

  Future<void> _pickMusic() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio, withData: true);
    if (result != null && result.files.single.bytes != null) {
      final f = result.files.single;
      setState(() {
        _musicBytes = f.bytes;
        _musicExt = f.extension ?? 'mp3';
        _musicName = f.name;
      });
    }
  }

  void _removeMusic() {
    setState(() {
      _musicBytes = null;
      _musicName = null;
    });
  }

  String _colorToHex(Color c) => '#${c.value.toRadixString(16).substring(2).toUpperCase()}';

  /// Opens a bottom sheet to type/edit the text placed directly on the
  /// photo/video — same style picker as the story editor, just presented
  /// as a sheet since this screen shows the preview inline, not full-screen.
  Future<void> _editTextOverlay() async {
    final controller = TextEditingController(text: _textOverlay);
    Color chosenColor = _overlayColor;
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return StatefulBuilder(builder: (sheetContext, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Add text on photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: null,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: chosenColor, fontSize: 22, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(hintText: 'Type here'),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: kTextOverlayColors.map((c) {
                    final selected = chosenColor.value == c.value;
                    return GestureDetector(
                      onTap: () => setSheetState(() => chosenColor = c),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(color: context.palette.tint, width: selected ? 3 : 1),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(sheetContext)
                        .pop({'text': controller.text.trim(), 'color': chosenColor}),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
    if (result != null) {
      final text = result['text'] as String;
      setState(() {
        _textOverlay = text.isEmpty ? null : text;
        _overlayColor = result['color'] as Color;
      });
    }
  }

  void _onOverlayDrag(DragUpdateDetails details, Size boxSize) {
    setState(() {
      final dx = (_overlayPosition.dx * boxSize.width + details.delta.dx) / boxSize.width;
      final dy = (_overlayPosition.dy * boxSize.height + details.delta.dy) / boxSize.height;
      _overlayPosition = Offset(dx.clamp(0.05, 0.95), dy.clamp(0.05, 0.95));
    });
  }

  /// Discards the current draft (media, caption, music, text overlay) —
  /// this screen lives in the bottom-nav tab bar rather than on the
  /// Navigator stack, so "cancel" means reset the form, and hand control
  /// back to the parent to switch tabs if it wants to.
  void _cancel() {
    setState(() {
      _mediaBytes = null;
      _captionCtrl.clear();
      _musicBytes = null;
      _musicName = null;
      _textOverlay = null;
      _overlayColor = Colors.white;
      _overlayPosition = const Offset(0.5, 0.85);
    });
    widget.onCancel?.call();
  }

  Future<void> _post() async {
    if (_mediaBytes == null) return;
    setState(() => _posting = true);
    try {
      final url = await _service.uploadMedia(_mediaBytes!, ext: _mediaExt, isVideo: _isVideo);
      String? musicUrl;
      if (_musicBytes != null) {
        musicUrl = await _service.uploadMusic(_musicBytes!, ext: _musicExt);
      }
      await _service.createPost(
        mediaUrl: url,
        mediaType: _isVideo ? 'video' : 'image',
        caption: _captionCtrl.text.trim().isEmpty ? null : _captionCtrl.text.trim(),
        musicUrl: musicUrl,
        musicTitle: _musicName,
        textOverlay: _textOverlay,
        textOverlayColor: _textOverlay != null ? _colorToHex(_overlayColor) : null,
        textOverlayX: _textOverlay != null ? _overlayPosition.dx : null,
        textOverlayY: _textOverlay != null ? _overlayPosition.dy : null,
      );
      if (mounted) {
        setState(() {
          _mediaBytes = null;
          _captionCtrl.clear();
          _musicBytes = null;
          _musicName = null;
          _textOverlay = null;
          _overlayColor = Colors.white;
          _overlayPosition = const Offset(0.5, 0.85);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Posted to Vobe!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to post: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.card,
      appBar: AppBar(
        title: const Text('New Post'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancel',
          onPressed: (_mediaBytes == null && _captionCtrl.text.isEmpty && _musicBytes == null)
              ? widget.onCancel
              : () => _confirmCancel(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final boxSize = Size(constraints.maxWidth, 260);
                return GestureDetector(
                  onTap: _mediaBytes == null ? _pickImage : null,
                  child: Container(
                    height: 260,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: context.palette.tint.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.palette.tint),
                    ),
                    child: _mediaBytes == null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add_photo_alternate_outlined,
                                    size: 48, color: AppColors.primaryPurple),
                                const SizedBox(height: 8),
                                Text('Tap to choose media', style: TextStyle(color: context.palette.textMuted)),
                              ],
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _isVideo
                                    ? Container(
                                        color: Colors.black87,
                                        child: const Center(
                                            child: Icon(Icons.play_circle_outline, color: Colors.white, size: 60)),
                                      )
                                    : Image.memory(_mediaBytes!, fit: BoxFit.cover, width: double.infinity),

                                // "Aa" button to add/edit text directly on the photo.
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Material(
                                    color: Colors.black.withOpacity(0.4),
                                    shape: const CircleBorder(),
                                    child: IconButton(
                                      icon: const Icon(Icons.text_fields, color: Colors.white, size: 20),
                                      tooltip: 'Add text',
                                      onPressed: _editTextOverlay,
                                    ),
                                  ),
                                ),

                                // The draggable text overlay itself.
                                if (_textOverlay != null && _textOverlay!.isNotEmpty)
                                  Positioned(
                                    left: _overlayPosition.dx * boxSize.width - 90,
                                    top: _overlayPosition.dy * boxSize.height - 18,
                                    width: 180,
                                    child: GestureDetector(
                                      onPanUpdate: (d) => _onOverlayDrag(d, boxSize),
                                      onTap: _editTextOverlay,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.25),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _textOverlay!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              color: _overlayColor, fontSize: 18, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Photo'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _captionCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Write a caption...'),
            ),
            const SizedBox(height: 16),

            // Music attachment
            _musicBytes == null
                ? OutlinedButton.icon(
                    onPressed: _pickMusic,
                    icon: const Icon(Icons.music_note_outlined),
                    label: const Text('Add music'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: context.palette.tint.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.music_note, color: AppColors.primaryPurple),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(_musicName ?? 'Track added',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w500)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: _removeMusic,
                        ),
                      ],
                    ),
                  ),

            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _posting ? null : () => _confirmCancel(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: (_mediaBytes == null || _posting) ? null : _post,
                    child: _posting
                        ? const SizedBox(
                            height: 20, width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Share Post'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Asks for confirmation before discarding a draft that has content in
  /// it, so a stray tap doesn't wipe out a post someone was writing.
  Future<void> _confirmCancel(BuildContext context) async {
    final hasContent = _mediaBytes != null || _captionCtrl.text.isNotEmpty || _musicBytes != null;
    if (!hasContent) {
      _cancel();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard post?'),
        content: const Text('Your photo, caption, and any changes will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Keep editing')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed == true) _cancel();
  }
}
