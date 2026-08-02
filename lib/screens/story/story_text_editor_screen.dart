import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import '../../services/story_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/story_poll_sticker.dart';

/// Shown right after picking a photo/video for a story. Lets the user add
/// a draggable text caption and/or a poll sticker on top of the media —
/// like WhatsApp Status — then posts the story.
///
/// Takes the picker's [XFile] directly rather than a raw file path — on
/// web, `path` is a blob: URL with no real filesystem behind it, so
/// `dart:io`'s File/Image.file can't read it. XFile.readAsBytes() works
/// identically on every platform, which is what keeps this screen safe on
/// web, Android, iOS, and desktop alike.
class StoryTextEditorScreen extends StatefulWidget {
  final XFile pickedFile;
  final bool isVideo;

  const StoryTextEditorScreen({super.key, required this.pickedFile, required this.isVideo});

  @override
  State<StoryTextEditorScreen> createState() => _StoryTextEditorScreenState();
}

class _StoryTextEditorScreenState extends State<StoryTextEditorScreen> {
  final _storyService = StoryService();
  final _textController = TextEditingController();
  final _textFocus = FocusNode();
  VideoPlayerController? _videoController;
  Uint8List? _imageBytes;

  String _caption = '';
  Color _captionColor = Colors.white;
  // Starts near the bottom, like WhatsApp Status — still fully draggable.
  Offset _captionOffset = const Offset(0.5, 0.85);
  bool _editingText = false;
  bool _posting = false;

  // Poll sticker — question + two options, draggable like the caption.
  String? _pollQuestion;
  String? _pollOptionA;
  String? _pollOptionB;
  Offset _pollOffset = const Offset(0.5, 0.4);

  @override
  void initState() {
    super.initState();
    if (widget.isVideo) {
      // On web, XFile.path is a blob: URL — networkUrl() can play that
      // directly. Off web, it's a real file path — use the file source.
      _videoController = (kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(widget.pickedFile.path))
          : VideoPlayerController.file(File(widget.pickedFile.path)))
        ..initialize().then((_) {
          if (!mounted) return;
          setState(() {});
          _videoController!
            ..setLooping(true)
            ..play();
        });
    } else {
      widget.pickedFile.readAsBytes().then((bytes) {
        if (mounted) setState(() => _imageBytes = bytes);
      });
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _textController.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  void _startEditingText() {
    setState(() {
      _editingText = true;
      _textController.text = _caption;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _textFocus.requestFocus());
  }

  void _confirmText() {
    setState(() {
      _caption = _textController.text.trim();
      _editingText = false;
    });
  }

  void _onDragUpdate(DragUpdateDetails details, Size screenSize) {
    setState(() {
      final dx = (_captionOffset.dx * screenSize.width + details.delta.dx) / screenSize.width;
      final dy = (_captionOffset.dy * screenSize.height + details.delta.dy) / screenSize.height;
      _captionOffset = Offset(dx.clamp(0.05, 0.95), dy.clamp(0.05, 0.95));
    });
  }

  void _onPollDrag(DragUpdateDetails details, Size screenSize) {
    setState(() {
      final dx = (_pollOffset.dx * screenSize.width + details.delta.dx) / screenSize.width;
      final dy = (_pollOffset.dy * screenSize.height + details.delta.dy) / screenSize.height;
      _pollOffset = Offset(dx.clamp(0.15, 0.85), dy.clamp(0.1, 0.9));
    });
  }

  /// Opens a bottom sheet to type a poll question and its two options.
  Future<void> _editPoll() async {
    final questionCtrl = TextEditingController(text: _pollQuestion);
    final optionACtrl = TextEditingController(text: _pollOptionA ?? 'Yes');
    final optionBCtrl = TextEditingController(text: _pollOptionB ?? 'No');

    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add a poll', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              TextField(
                controller: questionCtrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Ask a question'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: optionACtrl,
                decoration: const InputDecoration(hintText: 'Option 1'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: optionBCtrl,
                decoration: const InputDecoration(hintText: 'Option 2'),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  final question = questionCtrl.text.trim();
                  final a = optionACtrl.text.trim();
                  final b = optionBCtrl.text.trim();
                  if (question.isEmpty || a.isEmpty || b.isEmpty) return;
                  Navigator.of(sheetContext).pop({'question': question, 'a': a, 'b': b});
                },
                child: const Text('Done'),
              ),
            ],
          ),
        );
      },
    );

    if (result != null) {
      setState(() {
        _pollQuestion = result['question'];
        _pollOptionA = result['a'];
        _pollOptionB = result['b'];
      });
    }
  }

  String _colorToHex(Color c) => '#${c.value.toRadixString(16).substring(2).toUpperCase()}';

  Future<void> _post() async {
    setState(() => _posting = true);
    try {
      final bytes = await widget.pickedFile.readAsBytes();
      final ext = widget.isVideo ? 'mp4' : 'jpg';
      final url = await _storyService.uploadStory(bytes, ext: ext);
      final hasCaption = _caption.isNotEmpty;
      final hasPoll = _pollQuestion != null;
      await _storyService.createStory(
        mediaUrl: url,
        mediaType: widget.isVideo ? 'video' : 'image',
        caption: hasCaption ? _caption : null,
        captionColor: hasCaption ? _colorToHex(_captionColor) : null,
        captionX: hasCaption ? _captionOffset.dx : null,
        captionY: hasCaption ? _captionOffset.dy : null,
        pollQuestion: hasPoll ? _pollQuestion : null,
        pollOptionA: hasPoll ? _pollOptionA : null,
        pollOptionB: hasPoll ? _pollOptionB : null,
        pollX: hasPoll ? _pollOffset.dx : null,
        pollY: hasPoll ? _pollOffset.dy : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _posting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not post story: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.isVideo
              ? (_videoController != null && _videoController!.value.isInitialized
                  ? FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _videoController!.value.size.width,
                        height: _videoController!.value.size.height,
                        child: VideoPlayer(_videoController!),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator(color: Colors.white)))
              : (_imageBytes != null
                  ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                  : const Center(child: CircularProgressIndicator(color: Colors.white))),

          // The draggable caption itself, once confirmed.
          if (_caption.isNotEmpty && !_editingText)
            Positioned(
              left: _captionOffset.dx * screenSize.width - 100,
              top: _captionOffset.dy * screenSize.height - 20,
              child: GestureDetector(
                onPanUpdate: (d) => _onDragUpdate(d, screenSize),
                onTap: _startEditingText,
                child: Container(
                  width: 200,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _caption,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _captionColor, fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),

          // The draggable poll preview, once created.
          if (_pollQuestion != null && !_editingText)
            Positioned(
              left: _pollOffset.dx * screenSize.width - 120,
              top: _pollOffset.dy * screenSize.height - 60,
              child: GestureDetector(
                onPanUpdate: (d) => _onPollDrag(d, screenSize),
                onTap: _editPoll,
                child: StoryPollSticker(
                  question: _pollQuestion!,
                  optionA: _pollOptionA!,
                  optionB: _pollOptionB!,
                ),
              ),
            ),

          // Full-screen text entry, shown while typing/editing the caption.
          if (_editingText)
            Container(
              color: Colors.black54,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _textController,
                        focusNode: _textFocus,
                        autofocus: true,
                        maxLines: null,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _captionColor, fontSize: 24, fontWeight: FontWeight.bold),
                        cursorColor: _captionColor,
                        decoration: const InputDecoration(
                          hintText: 'Add text',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) => _confirmText(),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: kTextOverlayColors.map((c) {
                          final selected = _captionColor.value == c.value;
                          return GestureDetector(
                            onTap: () => setState(() => _captionColor = c),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: selected ? 3 : 1),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                      TextButton(
                        onPressed: _confirmText,
                        child: const Text('Done',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Top bar: close + add-poll + add-text buttons.
          if (!_editingText)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.poll_outlined, color: Colors.white),
                          tooltip: 'Add poll',
                          onPressed: _editPoll,
                        ),
                        IconButton(
                          icon: const Icon(Icons.text_fields, color: Colors.white),
                          tooltip: 'Add text',
                          onPressed: _startEditingText,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // Bottom bar: post button.
          if (!_editingText)
            Positioned(
              left: 0,
              right: 0,
              bottom: 24,
              child: SafeArea(
                top: false,
                child: Center(
                  child: ElevatedButton.icon(
                    onPressed: _posting ? null : _post,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                    ),
                    icon: _posting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send),
                    label: const Text('Send to Story'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
