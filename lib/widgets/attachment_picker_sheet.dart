import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../theme/app_theme.dart';

enum AttachmentKind { image, video, file }

/// A file the user picked to send in a chat message, already read into
/// memory so it can be uploaded the same way on web and mobile.
class PickedAttachment {
  final AttachmentKind kind;
  final Uint8List bytes;
  final String fileName;
  final String ext;
  final int sizeBytes;

  PickedAttachment({
    required this.kind,
    required this.bytes,
    required this.fileName,
    required this.ext,
    required this.sizeBytes,
  });
}

/// Bottom sheet offering Facebook-style attachment options — Camera, Photo,
/// Video, or File — and returns the picked attachment, or null if the user
/// backed out.
Future<PickedAttachment?> showAttachmentPicker(BuildContext context) {
  return showModalBottomSheet<PickedAttachment?>(
    context: context,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => const _AttachmentSheetContent(),
  );
}

class _AttachmentSheetContent extends StatefulWidget {
  const _AttachmentSheetContent();

  @override
  State<_AttachmentSheetContent> createState() => _AttachmentSheetContentState();
}

class _AttachmentSheetContentState extends State<_AttachmentSheetContent> {
  final _picker = ImagePicker();
  bool _working = false;

  Future<void> _finish(PickedAttachment? attachment) async {
    if (!mounted) return;
    Navigator.of(context).pop(attachment);
  }

  String _extOf(String name, String fallback) =>
      name.contains('.') ? name.split('.').last.toLowerCase() : fallback;

  Future<void> _pickImage(ImageSource source) async {
    setState(() => _working = true);
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 85);
      if (picked == null) {
        setState(() => _working = false);
        return;
      }
      final bytes = await picked.readAsBytes();
      await _finish(PickedAttachment(
        kind: AttachmentKind.image,
        bytes: bytes,
        fileName: picked.name,
        ext: _extOf(picked.name, 'jpg'),
        sizeBytes: bytes.length,
      ));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _pickVideo(ImageSource source) async {
    setState(() => _working = true);
    try {
      final picked = await _picker.pickVideo(source: source);
      if (picked == null) {
        setState(() => _working = false);
        return;
      }
      final bytes = await picked.readAsBytes();
      await _finish(PickedAttachment(
        kind: AttachmentKind.video,
        bytes: bytes,
        fileName: picked.name,
        ext: _extOf(picked.name, 'mp4'),
        sizeBytes: bytes.length,
      ));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _pickFile() async {
    setState(() => _working = true);
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      final file = result?.files.single;
      if (file == null || file.bytes == null) {
        setState(() => _working = false);
        return;
      }
      await _finish(PickedAttachment(
        kind: AttachmentKind.file,
        bytes: file.bytes!,
        fileName: file.name,
        ext: _extOf(file.name, 'bin'),
        sizeBytes: file.size,
      ));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_working) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(color: AppColors.primaryPurple)),
        ),
      );
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: context.palette.tint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AttachmentOption(
                  icon: Icons.camera_alt,
                  label: 'Camera',
                  color: Colors.pink,
                  onTap: () => _pickImage(ImageSource.camera),
                ),
                _AttachmentOption(
                  icon: Icons.photo,
                  label: 'Photo',
                  color: Colors.purple,
                  onTap: () => _pickImage(ImageSource.gallery),
                ),
                _AttachmentOption(
                  icon: Icons.videocam,
                  label: 'Video',
                  color: Colors.orange,
                  onTap: () => _pickVideo(ImageSource.gallery),
                ),
                _AttachmentOption(
                  icon: Icons.insert_drive_file,
                  label: 'File',
                  color: Colors.blueAccent,
                  onTap: _pickFile,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttachmentOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 26, backgroundColor: color, child: Icon(icon, color: Colors.white)),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 12, color: context.palette.textPrimary)),
          ],
        ),
      ),
    );
  }
}
