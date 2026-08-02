// Web implementation: fetches the media then triggers the browser's normal
// file-download flow (saves to the Downloads folder) — there's no OS photo
// gallery to save into from inside a browser sandbox.
import 'dart:html' as html;
import 'package:http/http.dart' as http;

/// Downloads a story's photo/video to the browser's Downloads folder.
/// Returns null on success, or an error message on failure.
Future<String?> downloadStoryMedia({
  required String url,
  required String mediaType,
  required String id,
}) async {
  try {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      return 'Download failed (${response.statusCode})';
    }

    final ext = mediaType == 'video' ? 'mp4' : 'jpg';
    final blob = html.Blob([response.bodyBytes]);
    final blobUrl = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: blobUrl)
      ..setAttribute('download', 'vobe_story_$id.$ext')
      ..click();
    html.Url.revokeObjectUrl(blobUrl);
    return null;
  } catch (e) {
    return 'Could not save: $e';
  }
}
