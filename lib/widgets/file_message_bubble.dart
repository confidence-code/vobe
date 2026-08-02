import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';

String formatFileSize(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB'];
  double size = bytes.toDouble();
  var unitIndex = 0;
  while (size >= 1024 && unitIndex < units.length - 1) {
    size /= 1024;
    unitIndex++;
  }
  final formatted = size >= 100 || unitIndex == 0 ? size.toStringAsFixed(0) : size.toStringAsFixed(1);
  return '$formatted ${units[unitIndex]}';
}

IconData _iconForExt(String? fileName) {
  final ext = (fileName ?? '').contains('.') ? fileName!.split('.').last.toLowerCase() : '';
  switch (ext) {
    case 'pdf':
      return Icons.picture_as_pdf;
    case 'doc':
    case 'docx':
      return Icons.description;
    case 'xls':
    case 'xlsx':
    case 'csv':
      return Icons.table_chart;
    case 'ppt':
    case 'pptx':
      return Icons.slideshow;
    case 'zip':
    case 'rar':
    case '7z':
      return Icons.folder_zip;
    case 'txt':
      return Icons.article;
    default:
      return Icons.insert_drive_file;
  }
}

/// A generic file (PDF, doc, zip, etc.) attached to a chat message — shown
/// as a compact row with a type icon, filename, and size. Tapping opens it
/// in the browser / a viewer app, same as tapping a file in Messenger.
class FileMessageBubble extends StatelessWidget {
  final String url;
  final String? fileName;
  final int? fileSize;
  final bool isMe;
  final bool uploading;

  const FileMessageBubble({
    super.key,
    required this.url,
    required this.fileName,
    required this.fileSize,
    required this.isMe,
    this.uploading = false,
  });

  Future<void> _open(BuildContext context) async {
    if (uploading) return;
    final uri = Uri.parse(url);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this file')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = isMe ? Colors.white : context.palette.textPrimary;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
      decoration: BoxDecoration(
        color: isMe ? AppColors.primaryPurple : context.palette.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              uploading
                  ? SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                    )
                  : Icon(_iconForExt(fileName), color: fg, size: 28),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName ?? 'File',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    if (fileSize != null)
                      Text(
                        uploading ? 'Uploading…' : formatFileSize(fileSize),
                        style: TextStyle(color: fg.withOpacity(0.75), fontSize: 11),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
