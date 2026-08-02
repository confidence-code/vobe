// Mobile/desktop implementation: saves the media into the device's actual
// photo gallery/camera roll via the `gal` package — matching WhatsApp's
// Status download behavior.
import 'dart:io';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Downloads a story's photo/video and saves it to the device gallery.
/// Returns null on success, or an error message on failure.
Future<String?> downloadStoryMedia({
  required String url,
  required String mediaType,
  required String id,
}) async {
  try {
    final hasAccess = await Gal.hasAccess();
    if (!hasAccess) {
      final granted = await Gal.requestAccess();
      if (!granted) return 'Please allow photo/video access to save stories.';
    }

    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      return 'Download failed (${response.statusCode})';
    }

    if (mediaType == 'video') {
      final dir = await getTemporaryDirectory();
      final tempFile = File('${dir.path}/vobe_story_$id.mp4');
      await tempFile.writeAsBytes(response.bodyBytes);
      await Gal.putVideo(tempFile.path);
      await tempFile.delete();
    } else {
      await Gal.putImageBytes(response.bodyBytes);
    }
    return null;
  } catch (e) {
    return 'Could not save: $e';
  }
}
